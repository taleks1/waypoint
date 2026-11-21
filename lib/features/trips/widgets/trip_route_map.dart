import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';

import '../models/trip.dart';
import '../models/itinerary_activity.dart';
import '../services/itinerary_service.dart';
import '../../../config/api_keys.dart';
import '../services/route_service.dart';
import '../services/google_route_service.dart';
import '../services/trip_route_preferences.dart';
import '../../explore/services/explore_place_service.dart';
import 'trip_timeline_widgets.dart';
import 'trip_route_marker.dart';
import 'trip_expense_sheet.dart';

class TripRouteMap extends StatefulWidget {
  final Trip trip;

  final TripRoutePreferences? routePreferences;

  const TripRouteMap({super.key, required this.trip, this.routePreferences});

  @override
  State<TripRouteMap> createState() => _TripRouteMapState();
}

class _TripRouteMapState extends State<TripRouteMap> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF0F7FA);

  // Keep each day's color consistent between the pins and day selector.
  static const _dayColors = <MaterialColor>[
    Colors.pink,
    Colors.yellow,
    Colors.teal,
    Colors.deepPurple,
    Colors.orange,
    Colors.blue,
    Colors.lightGreen,
    Colors.red,
    Colors.cyan,
    Colors.purple,
    Colors.brown,
    Colors.blueGrey,
  ];

  MaterialColor _dayColor(int day) =>
      _dayColors[(day - 1) % _dayColors.length];

  final MapController _osmController = MapController();
  gm.GoogleMapController? _googleController;
  bool _osmReady = false;
  final _googleMarkerIcons = <String, gm.BitmapDescriptor>{};
  final _pendingMarkerIcons = <String>{};

  static String _markerKey(String label, Color color) =>
      '$label-${color.toARGB32()}';

  void _changeZoom(bool zoomIn) {
    if (_useGoogleMap) {
      final controller = _googleController;
      if (controller == null) return;
      controller.animateCamera(
        zoomIn ? gm.CameraUpdate.zoomIn() : gm.CameraUpdate.zoomOut(),
      ).catchError((Object error) {
        debugPrint('Map zoom unavailable: ${error.runtimeType}');
      });
      return;
    }
    if (!_osmReady) return;
    try {
      final camera = _osmController.camera;
      final next = (camera.zoom + (zoomIn ? 1 : -1))
          .clamp(3.0, 18.0).toDouble();
      _osmController.move(camera.center, next);
    } catch (error) {
      debugPrint('Map zoom unavailable: ${error.runtimeType}');
    }
  }

  Widget _zoomControls() => Positioned(
    top: 12, right: 12,
    child: Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(13),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: const ValueKey('trip-map-zoom-in'),
            tooltip: 'Zoom in',
            onPressed: () => _changeZoom(true),
            icon: const Icon(Icons.add_rounded, color: darkTeal),
          ),
          const SizedBox(width: 42, child: Divider(height: 1)),
          IconButton(
            key: const ValueKey('trip-map-zoom-out'),
            tooltip: 'Zoom out',
            onPressed: () => _changeZoom(false),
            icon: const Icon(Icons.remove_rounded, color: darkTeal),
          ),
        ],
      ),
    ),
  );

  Color _stopColor(ItineraryActivity place) =>
      _dayColor(_dayNumber(place.date)).shade700;

  TripRouteStopLabel _labelForStop(
      int index, int count, bool startsAtGps) =>
      TripRouteMarkerLabels.forStop(
        index: index, count: count,
        selectedDay: _selectedDay != null,
        startsAtGps: startsAtGps,
      );

  gm.BitmapDescriptor _googleIcon(
      TripRouteStopLabel label, Color fallbackColor) {
    final color = TripRouteMarkerLabels.color(label.role, fallbackColor);
    return _googleMarkerIcons[_markerKey(label.text, color)] ??
        gm.BitmapDescriptor.defaultMarkerWithHue(
          HSVColor.fromColor(color).hue);
  }

  Future<void> _prepareGoogleIcons(
      List<ItineraryActivity> places, bool startsAtGps) async {
    if (_selectedDay == null) return;
    final entries = <({String text, Color color})>[
      if (startsAtGps)
        (text: TripRouteMarkerLabels.gps.text,
          color: TripRouteMarkerLabels.color(
            TripRouteStopRole.gps, teal)),
      for (var i = 0; i < places.length; i++)
        (
          text: _labelForStop(i, places.length, startsAtGps).text,
          color: TripRouteMarkerLabels.color(
            _labelForStop(i, places.length, startsAtGps).role,
            _stopColor(places[i]),
          ),
        ),
    ];
    var changed = false;
    for (final entry in entries) {
      final key = _markerKey(entry.text, entry.color);
      if (_googleMarkerIcons.containsKey(key) ||
          !_pendingMarkerIcons.add(key)) {
        continue;
      }
      try {
        final icon = await TripRouteMarkerGraphic.googleBitmap(
          label: entry.text, color: entry.color);
        if (!mounted) return;
        _googleMarkerIcons[key] = icon;
        changed = true;
      } catch (error) {
        debugPrint('Custom map marker unavailable: ${error.runtimeType}');
      } finally {
        _pendingMarkerIcons.remove(key);
      }
    }
    if (changed && mounted) setState(() {});
  }

  final RouteService _routeService = RouteService();
  final GoogleRouteService _googleRouteService = GoogleRouteService();
  static bool get _googleMapsAvailable => ApiKeys.googleMaps &&
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _useGoogleMap => _googleMapsAvailable;
  bool _routeFromGoogle = false;
  String? _providerNotice;
  final Map<String, Future<CalculatedRoute>> _timelineRoutes = {};
  late final TripRoutePreferences _routePreferences;
  final _placesService = ExplorePlaceService();
  final _expandedPlaces = <String>{};
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _expensesStream;

  late final Stream<List<ItineraryActivity>> _activitiesStream;

  // Open the route on Day 1; All Days remains available in the selector.
  int? _selectedDay = 1;
  int _requestNumber = 0;

  bool _optimizeByDistance = true;
  bool _calculating = false;
  bool _findingLocation = false;
  bool _useCurrentLocation = false;

  LatLng? _currentLocation;
  String? _locationError;

  CalculatedRoute? _route;
  String? _routeKey;
  String? _error;

  Trip get trip => widget.trip;

  @override
  void initState() {
    super.initState();
    _routePreferences = widget.routePreferences ?? TripRoutePreferences();
    _routePreferences.loadForTrip(widget.trip.id);
    _routePreferences.addListener(_onTransportChanged);
    _expensesStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(trip.id)
        .collection('expenses')
        .snapshots();
    _activitiesStream = ItineraryService().getActivities(trip.id);
  }

  @override
  void dispose() {
    _routePreferences.removeListener(_onTransportChanged);
    if (widget.routePreferences == null) _routePreferences.dispose();
    _placesService.dispose();
    _routeService.dispose();
    _googleRouteService.dispose();
    _osmController.dispose();
    super.dispose();
  }

  void _onTransportChanged() {
    if (mounted) {
      setState(_clearRoute);
    }
  }

  DateTime _dayOnly(DateTime date) {
    return DateTime.utc(date.year, date.month, date.day);
  }

  int get _daysCount {
    final count =
        _dayOnly(trip.endDate).difference(_dayOnly(trip.startDate)).inDays + 1;

    return math.max(1, count);
  }

  DateTime? get _selectedDate {
    if (_selectedDay == null) return null;

    return _dayOnly(trip.startDate).add(Duration(days: _selectedDay! - 1));
  }

  int _dayNumber(DateTime date) {
    return _dayOnly(date).difference(_dayOnly(trip.startDate)).inDays + 1;
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  bool _validCoordinates(double? lat, double? lon) {
    return lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;
  }

  int? _parseTime(String value) {
    final parts = value.trim().split(':');

    if (parts.length != 2) return null;

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);

    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }

    return hour * 60 + minute;
  }

  String _durationText(double seconds) {
    final minutes = (seconds / 60).ceil();
    final hours = minutes ~/ 60;
    final rest = minutes % 60;

    if (hours == 0) return '$minutes min';
    if (rest == 0) return '$hours h';

    return '$hours h $rest min';
  }

  String _distanceText(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }

    return '${meters.round()} m';
  }

  Future<void> _refreshLocation() async {
    if (_findingLocation) return;

    setState(() {
      _findingLocation = true;
      _locationError = null;
      _clearRoute();
    });

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();

      if (!enabled) {
        throw StateError('Turn on Location/GPS in your device settings.');
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw StateError('Location permission was denied.');
      }

      if (permission == LocationPermission.deniedForever) {
        throw StateError(
          'Location permission is blocked. '
          'Enable it in app settings.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      if (!mounted) return;

      setState(() {
        if (_selectedDay == null) return;
        _currentLocation = LatLng(position.latitude, position.longitude);
        _useCurrentLocation = true;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _useCurrentLocation = false;
        _currentLocation = null;
        _locationError = error.toString().replaceFirst(
          RegExp(r'^(Bad state|Exception): '),
          '',
        );
      });
    } finally {
      if (mounted) {
        setState(() {
          _findingLocation = false;
        });
      }
    }
  }

  void _toggleLocation(bool enabled) {
    if (enabled) {
      _refreshLocation();
      return;
    }

    setState(() {
      _useCurrentLocation = false;
      _currentLocation = null;
      _locationError = null;
      _clearRoute();
    });
  }

  int _compareScheduled(ItineraryActivity first, ItineraryActivity second) {
    final dayCompare = _dayOnly(first.date).compareTo(_dayOnly(second.date));

    if (dayCompare != 0) return dayCompare;

    return ItineraryActivity.compareOrder(first, second);
  }

  String _keyFor(List<ItineraryActivity> activities) {
    return '${_selectedDay ?? 'all'}|'
        '${_modesFor(activities, _useCurrentLocation ? _currentLocation : null).map((mode) => mode.name).join(',')}|'
        '$_optimizeByDistance|'
        '${_useCurrentLocation ? _currentLocation : 'none'}|'
        '${activities.map((a) => '${a.id}:'
            '${a.date.millisecondsSinceEpoch}:'
            '${a.position}:${a.time}:${a.latitude}:${a.longitude}').join(';')}';
  }

  List<ItineraryActivity> _bestGroup(
    List<ItineraryActivity> group,
    LatLng? start,
    LatLng? end,
  ) {
    if (group.length < 2) {
      return List.of(group);
    }

    final count = group.length;
    final calculator = Distance();

    final points = group.map((place) {
      return LatLng(place.latitude!, place.longitude!);
    }).toList();

    double meters(LatLng first, LatLng second) {
      return calculator.as(LengthUnit.Meter, first, second);
    }

    final distances = List.generate(
      count,
      (i) => List<double>.generate(count, (j) {
        if (i == j) return 0.0;

        return meters(points[i], points[j]);
      }),
    );

    double pathCost(List<int> order) {
      var total = start == null ? 0.0 : meters(start, points[order.first]);

      for (var i = 1; i < order.length; i++) {
        total += distances[order[i - 1]][order[i]];
      }

      if (end != null) {
        total += meters(points[order.last], end);
      }

      return total;
    }

    late List<int> bestOrder;

    if (count <= 12) {
      final states = 1 << count;

      final dp = List.generate(
        states,
        (_) => List<double>.filled(count, double.infinity),
      );

      final parent = List.generate(states, (_) => List<int>.filled(count, -1));

      for (var i = 0; i < count; i++) {
        dp[1 << i][i] = start == null ? 0.0 : meters(start, points[i]);
      }

      for (var mask = 1; mask < states; mask++) {
        for (var last = 0; last < count; last++) {
          if ((mask & (1 << last)) == 0 || dp[mask][last].isInfinite) {
            continue;
          }

          for (var next = 0; next < count; next++) {
            if ((mask & (1 << next)) != 0) continue;

            final nextMask = mask | (1 << next);
            final candidate = dp[mask][last] + distances[last][next];

            if (candidate + 0.001 < dp[nextMask][next]) {
              dp[nextMask][next] = candidate;
              parent[nextMask][next] = last;
            }
          }
        }
      }

      final full = states - 1;
      var bestEnd = 0;

      double finalCost(int last) {
        return dp[full][last] + (end == null ? 0.0 : meters(points[last], end));
      }

      for (var i = 1; i < count; i++) {
        if (finalCost(i) < finalCost(bestEnd)) {
          bestEnd = i;
        }
      }

      bestOrder = List<int>.filled(count, 0);

      var mask = full;
      var last = bestEnd;

      for (var i = count - 1; i >= 0; i--) {
        bestOrder[i] = last;

        final previous = parent[mask][last];

        mask ^= 1 << last;
        last = previous;
      }
    } else {
      var shortest = double.infinity;
      bestOrder = List<int>.generate(count, (i) => i);

      for (var initial = 0; initial < count; initial++) {
        final remaining = <int>{
          for (var i = 0; i < count; i++)
            if (i != initial) i,
        };

        final order = <int>[initial];
        var current = initial;

        while (remaining.isNotEmpty) {
          var nearest = remaining.first;

          for (final i in remaining) {
            if (distances[current][i] < distances[current][nearest]) {
              nearest = i;
            }
          }

          order.add(nearest);
          remaining.remove(nearest);
          current = nearest;
        }

        var improved = true;

        while (improved) {
          improved = false;

          for (var i = 0; i < count - 1; i++) {
            for (var j = i + 1; j < count; j++) {
              final reversed = <int>[
                ...order.take(i),
                ...order.sublist(i, j + 1).reversed,
                ...order.skip(j + 1),
              ];

              if (pathCost(reversed) + 0.001 < pathCost(order)) {
                order
                  ..clear()
                  ..addAll(reversed);

                improved = true;
              }
            }
          }
        }

        final length = pathCost(order);

        if (length < shortest) {
          shortest = length;
          bestOrder = List.of(order);
        }
      }
    }

    return [for (final index in bestOrder) group[index]];
  }

  List<ItineraryActivity> _optimizeRespectingTime(
    List<ItineraryActivity> scheduled,
    LatLng? origin,
  ) {
    final result = <ItineraryActivity>[];
    var index = 0;

    while (index < scheduled.length) {
      final current = scheduled[index];
      final day = _dayOnly(current.date);

      // Reservations never move, even when no manual time was provided.
      // Likewise, a manually timed stop stays in its saved position.
      if (current.reservationId != null ||
          _parseTime(current.time) != null) {
        result.add(current);
        index++;
        continue;
      }

      // Only a continuous block of untimed, unreserved places is flexible.
      // This keeps bookings and manual time windows in their original order.
      final group = <ItineraryActivity>[];
      while (index < scheduled.length) {
        final candidate = scheduled[index];
        if (_dayOnly(candidate.date) != day ||
            candidate.reservationId != null ||
            _parseTime(candidate.time) != null) {
          break;
        }
        group.add(candidate);
        index++;
      }

      final start = result.isNotEmpty &&
              _dayOnly(result.last.date) == day
          ? LatLng(result.last.latitude!, result.last.longitude!)
          : origin;

      final end = index < scheduled.length &&
              _dayOnly(scheduled[index].date) == day
          ? LatLng(scheduled[index].latitude!,
              scheduled[index].longitude!)
          : null;

      result.addAll(_bestGroup(group, start, end));
    }

    return result;
  }

  void _clearRoute() {
    _requestNumber++;
    _route = null;
    _routeKey = null;
    _routeFromGoogle = false;
    _providerNotice = null;
    _error = null;
    _calculating = false;
  }

  Future<void> _showRoute(List<ItineraryActivity> activities, {
    bool explicitGoogleRequest = false,
  }) async {
    final useOrigin = _useCurrentLocation && _currentLocation != null;

    if (_selectedDay == null ||
        activities.length < (useOrigin ? 1 : 2) ||
        activities.length > (useOrigin ? 24 : 25) ||
        _calculating ||
        _findingLocation) {
      return;
    }

    final key = _keyFor(activities);
    // Keep the already displayed response when the same Google route is
    // requested again. Never charge the user for a redundant button press.
    if (explicitGoogleRequest && _routeFromGoogle &&
        _route != null && _routeKey == key && _error == null) {
      return;
    }
    final request = ++_requestNumber;
    final retry = _error != null;

    setState(() {
      _calculating = true;
      _route = null;
      _routeKey = null;
      _routeFromGoogle = false;
      _providerNotice = null;
      _error = null;
    });

    try {
      final stops = <LatLng>[
        if (useOrigin) _currentLocation!,
        for (final activity in activities)
          LatLng(activity.latitude!, activity.longitude!),
      ];

      final modes = _modesFor(activities, useOrigin ? _currentLocation : null);
      if (retry) _forgetRoute(stops, modes);
      CalculatedRoute? googleResult;
      String? providerNotice;
      if (explicitGoogleRequest && _useGoogleMap) {
        if (GoogleRouteService.configured &&
            GoogleRouteService.supports(stops, modes)) {
          try {
            googleResult = await _googleRouteService.calculateRoute(
              stops: stops, mode: modes.first,
            );
          } catch (_) {
            providerNotice = 'Google Routes unavailable. Using Geoapify.';
          }
        } else {
          providerNotice = 'Using Geoapify for this route.';
        }
      }
      if (!mounted || request != _requestNumber) return;
      final result = googleResult ?? await _routeForModes(stops, modes);

      if (!mounted || request != _requestNumber) return;

      setState(() {
        _route = result;
        _routeKey = key;
        _routeFromGoogle = googleResult != null;
        _providerNotice = providerNotice;
        _calculating = false;
      });
    } catch (error) {
      if (!mounted || request != _requestNumber) return;

      setState(() {
        _error = error.toString().replaceFirst(
          RegExp(r'^(Bad state|Exception): '),
          '',
        );
        _calculating = false;
      });
    }
  }

  void _showPlaceDetails(ItineraryActivity activity) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                activity.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: darkTeal,
                ),
              ),
              const SizedBox(height: 12),
              Text('Date: ${_formatDate(activity.date)}'),
              if (activity.address?.isNotEmpty == true)
                Text('Address: ${activity.address}'),
              if (activity.category?.isNotEmpty == true)
                Text('Category: ${activity.category}'),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _daySelector() {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All Days'),
              selected: _selectedDay == null,
              onSelected: (_) {
                setState(() {
                  _selectedDay = null;
                  _useCurrentLocation = false;
                  _currentLocation = null;
                  _locationError = null;
                  _clearRoute();
                });
              },
            ),
          ),
          ...List.generate(_daysCount, (index) {
            final day = index + 1;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: _dayColor(day).shade100,
                    shape: BoxShape.circle,
                    border: Border.all(color: _dayColor(day).shade600),
                  ),
                ),
                label: Text('Day $day'),
                selected: _selectedDay == day,
                showCheckmark: false,
                onSelected: (_) {
                  setState(() {
                    _selectedDay = day;
                    _clearRoute();
                  });
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _transportSelector(
    List<ItineraryActivity> activities,
    LatLng? origin,
  ) {
    final ids = _stopIds(activities, origin);
    final modes = _modesFor(activities, origin);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final mode in RouteTransportMode.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(tripTransportIcon(mode), size: 17),
                    const SizedBox(width: 5),
                    Text(mode.label),
                  ],
                ),
                selected:
                    modes.isNotEmpty && modes.every((value) => value == mode),
                onSelected: ids.length < 2
                    ? null
                    : (_) {
                        final hadRoute = _route != null;
                        _routePreferences.setModes(ids, mode);
                        if (hadRoute) _showRoute(activities);
                      },
              ),
            ),
        ],
      ),
    );
  }

  Widget _routeOrderSelector() {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: const Text('Optimize nearby places'),
      subtitle: const Text(
        'Locally improves the displayed route using coordinates, without API calls. Timed stops and bookings stay fixed.',
        style: TextStyle(fontSize: 12),
      ),
      value: _optimizeByDistance,
      activeTrackColor: teal.withValues(alpha: 0.4),
      onChanged: (value) {
        setState(() {
          _optimizeByDistance = value;
          _clearRoute();
        });
      },
    );
  }

  Widget _locationSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Start from my current location'),
          subtitle: const Text(
            'Use your GPS position as the first route point.',
            style: TextStyle(fontSize: 12),
          ),
          value: _useCurrentLocation,
          onChanged: _findingLocation ? null : _toggleLocation,
          activeTrackColor: teal.withValues(alpha: 0.4),
        ),

        if (_findingLocation)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('Finding your location...'),
              ],
            ),
          ),

        if (_useCurrentLocation && _currentLocation != null)
          Row(
            children: [
              const Icon(Icons.my_location, color: teal, size: 17),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Using your last GPS fix as the start.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton.icon(
                onPressed: _findingLocation ? null : _refreshLocation,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Refresh'),
              ),
            ],
          ),

        if (_locationError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _locationError!,
              style: const TextStyle(color: Colors.deepOrange, fontSize: 12),
            ),
          ),
      ],
    );
  }

  static const _gpsId = 'current-location';

  List<String> _stopIds(List<ItineraryActivity> places, LatLng? origin) => [
    if (origin != null) _gpsId,
    for (final place in places) place.id,
  ];

  List<RouteTransportMode> _modesFor(
    List<ItineraryActivity> places,
    LatLng? origin,
  ) {
    final ids = _stopIds(places, origin);
    return [
      for (var i = 0; i < ids.length - 1; i++)
        _routePreferences.modeFor(ids[i], ids[i + 1]),
    ];
  }

  String _timelineKey(List<LatLng> stops, List<RouteTransportMode> modes) =>
      '${modes.map((m) => m.name).join(',')}:${stops.map((p) => '${p.latitude},${p.longitude}').join('|')}';

  Future<CalculatedRoute> _routeForModes(
    List<LatLng> stops,
    List<RouteTransportMode> modes,
  ) => _timelineRoutes.putIfAbsent(_timelineKey(stops, modes), () async {
    if (modes.isEmpty || stops.length != modes.length + 1) {
      throw ArgumentError('A route needs at least two stops.');
    }
    if (modes.every((mode) => mode == modes.first)) {
      return _routeService.calculateRoute(stops: stops, mode: modes.first);
    }
    // Each leg may use a different mode; combine actual routed geometry.
    final routes = await Future.wait([
      for (var i = 0; i < modes.length; i++)
        _routeForModes([stops[i], stops[i + 1]], [modes[i]]),
    ]);
    return CalculatedRoute(
      coordinates: [for (final route in routes) ...route.coordinates],
      distanceMeters: routes.fold<double>(
        0,
        (total, route) => total + route.distanceMeters,
      ),
      durationSeconds: routes.fold<double>(
        0,
        (total, route) => total + route.durationSeconds,
      ),
      legs: [
        for (final route in routes)
          RouteLegInfo(
            distanceMeters: route.distanceMeters,
            durationSeconds: route.durationSeconds,
          ),
      ],
    );
  });

  void _forgetRoute(List<LatLng> stops, List<RouteTransportMode> modes) {
    _timelineRoutes.remove(_timelineKey(stops, modes));
    for (var i = 0; i < modes.length; i++) {
      _timelineRoutes.remove(
        _timelineKey([stops[i], stops[i + 1]], [modes[i]]),
      );
    }
  }

  Future<void> _selectLeg(
    List<ItineraryActivity> places,
    LatLng? origin,
    int index,
    List<LatLng> stops,
    List<RouteTransportMode> modes,
  ) async {
    final ids = _stopIds(places, origin);
    final names = [
      if (origin != null) 'My current location',
      for (final place in places) place.title,
    ];
    final selected = await showTripTransportPicker(
      context,
      from: names[index],
      to: names[index + 1],
      current: modes[index],
    );
    if (!mounted || selected == null) return;
    final hadRoute = _route != null;
    if (selected == modes[index]) {
      _forgetRoute(stops, modes);
    }
    _routePreferences.setMode(ids[index], ids[index + 1], selected);
    setState(_clearRoute);
    if (hadRoute && _selectedDay != null) await _showRoute(places);
  }

  String _modeSummary(List<ItineraryActivity> places, LatLng? origin) {
    final modes = _modesFor(places, origin).toSet();
    return modes.isEmpty
        ? 'Travel routes'
        : modes.length == 1
        ? modes.first.label
        : 'Mixed transport';
  }

  String? _activityCost(
    String id,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
  ) {
    final totals = <String, double>{};
    for (final expense in expenses) {
      final data = expense.data();
      if (data['activityId'] != id) continue;
      final currency = tripExpenseCurrency(data);
      totals.update(
        currency,
        (value) => value + tripExpenseAmount(data),
        ifAbsent: () => tripExpenseAmount(data),
      );
    }
    return totals.isEmpty
        ? null
        : totals.entries
              .map((e) => formatTripMoney(e.value, e.key))
              .join(' · ');
  }

  Future<void> _directions(
    LatLng from,
    LatLng to,
    RouteTransportMode mode,
  ) async {
    final travelMode = switch (mode) {
      RouteTransportMode.walking => 'walking',
      RouteTransportMode.driving => 'driving',
      RouteTransportMode.cycling => 'bicycling',
      RouteTransportMode.transit => 'transit',
    };
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': '${from.latitude},${from.longitude}',
      'destination': '${to.latitude},${to.longitude}',
      'travelmode': travelMode,
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Directions may be unavailable on this device.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open directions.')),
      );
    }
  }

  Widget _dayTimeline(
    List<ItineraryActivity> places, {
    required int firstNumber,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
    LatLng? origin,
    CalculatedRoute? calculated,
  }) {
    final stops = <LatLng>[
      ?origin,
      for (final place in places) LatLng(place.latitude!, place.longitude!),
    ];
    final modes = _modesFor(places, origin);
    final canCalculate = stops.length >= 2 && stops.length <= 25;
    return FutureBuilder<CalculatedRoute>(
      key: ValueKey('$firstNumber:${_timelineKey(stops, modes)}'),
      future: canCalculate && calculated == null
          ? _routeForModes(stops, modes)
          : null,
      builder: (context, snapshot) {
        final route =
            calculated ??
            (snapshot.connectionState == ConnectionState.done
                ? snapshot.data
                : null);
        String label(int index) {
          if (route != null && route.legs.length == stops.length - 1) {
            final leg = route.legs[index];
            return '${tripTravelDuration(leg.durationSeconds)} · ${tripTravelDistance(leg.distanceMeters)}';
          }
          if (!canCalculate) return 'Open directions';
          if (snapshot.hasError || route != null) {
            return 'Route unavailable · Tap to retry';
          }
          return 'Calculating ${modes[index].label.toLowerCase()} route…';
        }

        Widget leg(int index) => TripTimelineTravelRow(
          horizontalInset: 6,
          mode: modes[index],
          label: label(index),
          onSelect: () => _selectLeg(places, origin, index, stops, modes),
          onDirections: () =>
              _directions(stops[index], stops[index + 1], modes[index]),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (origin != null && places.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'My current location',
                  style: TextStyle(
                    color: darkTeal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              leg(0),
            ],
            for (var i = 0; i < places.length; i++) ...[
              TripTimelinePlaceCard(
                horizontalInset: 0,
                activity: places[i],
                index: firstNumber + i - 1,
                tripId: trip.id,
                placesService: _placesService,
                cost: _activityCost(places[i].id, expenses),
                expanded: _expandedPlaces.contains(places[i].id),
                onToggle: () => setState(() {
                  if (!_expandedPlaces.add(places[i].id)) {
                    _expandedPlaces.remove(places[i].id);
                  }
                }),
                details: [
                  if (places[i].address?.isNotEmpty == true) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: Color(0xFF527487),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            places[i].address!,
                            style: const TextStyle(
                              color: Color(0xFF527487),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (places[i].description.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(
                        places[i].description,
                        style: const TextStyle(
                          color: darkTeal,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: () => _showPlaceDetails(places[i]),
                    icon: const Icon(Icons.info_outline, size: 17),
                    label: const Text('Place details'),
                  ),
                ],
              ),
              if (i < places.length - 1) leg(i + (origin == null ? 0 : 1)),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _placesOnMap(
    List<ItineraryActivity> activities,
    CalculatedRoute? visibleRoute,
    LatLng? origin,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
  ) {
    if (activities.isEmpty) {
      return [const Text('No places added for this day yet.')];
    }
    if (_selectedDay != null) {
      return [
        _dayTimeline(
          activities,
          firstNumber: 1,
          origin: origin,
          calculated: visibleRoute,
          expenses: expenses,
        ),
      ];
    }
    final groups = <int, List<ItineraryActivity>>{};
    for (final activity in activities) {
      (groups[_dayNumber(activity.date)] ??= []).add(activity);
    }
    var number = 1;
    final widgets = <Widget>[];
    for (final entry in groups.entries) {
      widgets.addAll([
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(
            'Day ${entry.key} · ${_formatDate(entry.value.first.date)}',
            style: const TextStyle(
              color: darkTeal,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _dayTimeline(entry.value, firstNumber: number, expenses: expenses),
        const SizedBox(height: 10),
      ]);
      number += entry.value.length;
    }
    return widgets;
  }

  Marker _placeMarker(
      ItineraryActivity activity, int index, int count, bool startsAtGps) {
    final day = _dayNumber(activity.date);
    if (_selectedDay == null) {
      // All Days is an overview, not a continuous route.
      return Marker(
        point: LatLng(activity.latitude!, activity.longitude!),
        width: 28, height: 35,
        alignment: Alignment.bottomCenter,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showPlaceDetails(activity),
          child: Tooltip(
            message: 'Day $day · ${activity.title}',
            child: CustomPaint(
              painter: _TripPlacePinPainter(_dayColor(day)),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
    }
    final label = _labelForStop(index, count, startsAtGps);
    final color = TripRouteMarkerLabels.color(label.role, _stopColor(activity));
    return Marker(
      point: LatLng(activity.latitude!, activity.longitude!),
      width: TripRouteMarkerLabels.width(label.text),
      height: TripRouteMarkerGraphic.height,
      alignment: Alignment.bottomCenter,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showPlaceDetails(activity),
        child: Tooltip(
          message: '${label.text} · ${activity.title}',
          child: TripRouteMarkerGraphic(label: label.text, color: color),
        ),
      ),
    );
  }

  gm.LatLng _googlePoint(LatLng point) =>
      gm.LatLng(point.latitude, point.longitude);

  Widget _googleMap({
    required String mapKey,
    required LatLng center,
    required List<LatLng> points,
    required List<ItineraryActivity> activities,
    required LatLng? destination,
    required LatLng? origin,
    required CalculatedRoute? route,
  }) {
    return gm.GoogleMap(
      key: ValueKey('google:$mapKey'),
      initialCameraPosition: gm.CameraPosition(
        target: _googlePoint(center), zoom: 13,
      ),
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      zoomGesturesEnabled: true,
      scrollGesturesEnabled: true,
      rotateGesturesEnabled: true,
      // Map gestures should win over the surrounding itinerary scroll.
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(
          () => EagerGestureRecognizer()),
      },
      compassEnabled: true,
      markers: {
        if (destination != null && activities.isEmpty)
          gm.Marker(
            markerId: const gm.MarkerId('destination'),
            position: _googlePoint(destination),
            icon: gm.BitmapDescriptor.defaultMarkerWithHue(
              gm.BitmapDescriptor.hueAzure,
            ),
            infoWindow: gm.InfoWindow(title: trip.destination),
          ),
        if (origin != null)
          gm.Marker(
            markerId: const gm.MarkerId('current-location'),
            position: _googlePoint(origin),
            icon: _googleIcon(TripRouteMarkerLabels.gps, teal),
            infoWindow: const gm.InfoWindow(title: 'START · You are here'),
          ),
        for (var index = 0; index < activities.length; index++)
          gm.Marker(
            markerId: gm.MarkerId('place:${activities[index].id}'),
            position: gm.LatLng(
              activities[index].latitude!, activities[index].longitude!),
            icon: _selectedDay != null
                ? _googleIcon(
                    _labelForStop(index, activities.length, origin != null),
                    _stopColor(activities[index]))
                : gm.BitmapDescriptor.defaultMarkerWithHue(
                    HSVColor.fromColor(
                      _dayColor(_dayNumber(activities[index].date))).hue),
            infoWindow: gm.InfoWindow(
              title: _selectedDay == null
                  ? 'Day ${_dayNumber(activities[index].date)} · ${activities[index].title}'
                  : '${_labelForStop(index, activities.length, origin != null).text} · ${activities[index].title}',
            ),
            consumeTapEvents: true,
            onTap: () => _showPlaceDetails(activities[index]),
          ),
      },
      polylines: {
        if (route != null)
          gm.Polyline(
            polylineId: const gm.PolylineId('daily-route'),
            points: route.coordinates.map(_googlePoint).toList(),
            color: teal, width: 5,
          ),
      },
      onMapCreated: (controller) async {
        _googleController = controller;
        _prepareGoogleIcons(activities, origin != null);
        if (points.length < 2 || points.every((p) => p == points.first)) {
          return;
        }
        final minLat = points.map((p) => p.latitude).reduce(math.min);
        final maxLat = points.map((p) => p.latitude).reduce(math.max);
        final minLng = points.map((p) => p.longitude).reduce(math.min);
        final maxLng = points.map((p) => p.longitude).reduce(math.max);
        final crossesDateline = maxLng - minLng > 180;
        try {
          await controller.moveCamera(gm.CameraUpdate.newLatLngBounds(
            gm.LatLngBounds(
              southwest: gm.LatLng(minLat, crossesDateline ? maxLng : minLng),
              northeast: gm.LatLng(maxLat, crossesDateline ? minLng : maxLng),
            ),
            45,
          ));
        } catch (_) {
          // The initial camera remains usable if layout or the map is not ready.
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _daySelector(),
        const SizedBox(height: 8),

        if (_selectedDay != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Day $_selectedDay • '
              '${_formatDate(_selectedDate!)}',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: darkTeal,
              ),
            ),
          ),

        StreamBuilder<List<ItineraryActivity>>(
          stream: _activitiesStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Could not load itinerary places.'),
              );
            }

            if (!snapshot.hasData) {
              return const SizedBox(
                height: 300,
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final allMapped = snapshot.data!.where((activity) {
              final day = _dayNumber(activity.date);
              return day >= 1 &&
                  day <= _daysCount &&
                  _validCoordinates(activity.latitude, activity.longitude);
            }).toList();

            final scheduled = allMapped.where((activity) {
              return _selectedDay == null ||
                  _dayNumber(activity.date) == _selectedDay;
            }).toList()..sort(_compareScheduled);

            final origin = _selectedDay != null && _useCurrentLocation
                ? _currentLocation
                : null;

            final activities = _selectedDay != null && _optimizeByDistance
                ? _optimizeRespectingTime(scheduled, origin)
                : scheduled;

            final LatLng? destination =
                _validCoordinates(trip.latitude, trip.longitude)
                ? LatLng(trip.latitude!, trip.longitude!)
                : null;

            final LatLng? center =
                origin ??
                (activities.isNotEmpty
                    ? LatLng(
                        activities.first.latitude!,
                        activities.first.longitude!,
                      )
                    : destination ??
                          (allMapped.isNotEmpty
                              ? LatLng(
                                  allMapped.first.latitude!,
                                  allMapped.first.longitude!,
                                )
                              : null));

            if (center == null) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No location available for the map.'),
              );
            }

            final visibleRoute = _routeKey == _keyFor(activities) &&
                (!_routeFromGoogle || _useGoogleMap) ? _route : null;

            final fromHere = origin != null;

            final markers = <Marker>[
              if (destination != null && activities.isEmpty)
                Marker(
                  point: destination,
                  width: 44,
                  height: 48,
                  alignment: Alignment.bottomCenter,
                  child: Tooltip(
                    message: trip.destination,
                    child: const Icon(
                      Icons.location_on, color: Colors.blueAccent, size: 44),
                  ),
                ),
              if (origin != null)
                Marker(
                  point: origin,
                  width: TripRouteMarkerLabels.width('START'),
                  height: TripRouteMarkerGraphic.height,
                  alignment: Alignment.bottomCenter,
                  child: const Tooltip(
                    message: 'START · Your current location',
                    child: TripRouteMarkerGraphic(
                      label: 'START', color: Color(0xFF18845D)),
                  ),
                ),
              for (var index = 0; index < activities.length; index++)
                _placeMarker(
                  activities[index], index, activities.length, origin != null),
            ];

            final visiblePoints = <LatLng>[
              ?origin,

              for (final activity in activities)
                LatLng(activity.latitude!, activity.longitude!),

              if (activities.isEmpty && destination != null) destination,

              if (visibleRoute != null) ...visibleRoute.coordinates,
            ];

            final hasDifferentPoints =
                visiblePoints.length >= 2 &&
                visiblePoints.any((point) => point != visiblePoints.first);

            final cameraFit = hasDifferentPoints
                ? CameraFit.coordinates(
                    coordinates: visiblePoints,
                    padding: const EdgeInsets.all(45),
                    maxZoom: 15,
                  )
                : null;

            // Do not remount the map when route calculations finish: that
            // previously reset user-controlled pinch and button zoom.
            final mapKey =
                '${trip.id}:${_selectedDay ?? 'all'}:'
                '${activities.map((a) => '${a.id}:${a.latitude}:${a.longitude}').join('|')}:$origin';

            final canRoute =
                _selectedDay != null &&
                !_calculating &&
                !_findingLocation &&
                activities.length >= (fromHere ? 1 : 2) &&
                activities.length <= (fromHere ? 24 : 25);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 340,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _useGoogleMap
                              ? _googleMap(
                                  mapKey: mapKey,
                                  center: center,
                                  points: visiblePoints,
                                  activities: activities,
                                  destination: destination,
                                  origin: origin,
                                  route: visibleRoute,
                                )
                              : FlutterMap(
                                  key: ValueKey(mapKey),
                                  mapController: _osmController,
                                  options: MapOptions(
                                    onMapReady: () => _osmReady = true,
                                    initialCenter: center,
                                    initialZoom: 13,
                                    initialCameraFit: cameraFit,
                                    minZoom: 3,
                                    maxZoom: 18,
                                    interactionOptions: const InteractionOptions(
                                      flags: InteractiveFlag.all,
                                    ),
                                  ),
                                  children: [
                                    TileLayer(
                                      urlTemplate:
                                          'https://tile.openstreetmap.org/'
                                          '{z}/{x}/{y}.png',
                                      userAgentPackageName:
                                          'com.example.waypoint',
                                    ),
                                    if (visibleRoute != null)
                                      PolylineLayer(
                                        polylines: [
                                          Polyline(
                                            points: visibleRoute.coordinates,
                                            color: teal,
                                            strokeWidth: 5,
                                          ),
                                        ],
                                      ),
                                    MarkerLayer(markers: markers),
                                    SimpleAttributionWidget(
                                      source: const Text(
                                        'OpenStreetMap contributors',
                                        style: TextStyle(fontSize: 10),
                                      ),
                                      onTap: () => launchUrl(
                                        Uri.parse(
                                          'https://www.openstreetmap.org/copyright',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        _zoomControls(),
                      ],
                    ),
                  ),
                ),
                if (_selectedDay != null && activities.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'START · ${origin != null ? 'Your GPS location' : activities.first.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF18845D),
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          'FINISH · ${activities.last.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: darkTeal,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 16),
                if (_selectedDay != null) ...[
                  const Text(
                    'Plan a route',
                    style: TextStyle(
                      fontSize: 17,
                      color: darkTeal,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _transportSelector(activities, origin),
                  _locationSelector(),
                  _routeOrderSelector(),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: teal),
                      onPressed: canRoute
                           ? () => _showRoute(activities, explicitGoogleRequest: true)
                           : null,
                      icon: _calculating
                          ? const SizedBox(
                              height: 17,
                              width: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.route),
                      label: Text(
                        _calculating ? 'Calculating...' : 'Show Route',
                      ),
                    ),
                  ),
                  if (activities.length < (fromHere ? 1 : 2))
                    const Padding(
                      padding: EdgeInsets.only(top: 7),
                      child: Text('Add more places to calculate a route.'),
                    ),
                  if (activities.length > (fromHere ? 24 : 25))
                    const Padding(
                      padding: EdgeInsets.only(top: 7),
                      child: Text('Too many stops for one route.'),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  if (_providerNotice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_providerNotice!, style: const TextStyle(fontSize: 12)),
                    ),
                  if (visibleRoute != null)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: teal.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.route, color: teal),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${_distanceText(visibleRoute.distanceMeters)} · '
                              '${_durationText(visibleRoute.durationSeconds)}',
                              style: const TextStyle(
                                color: darkTeal,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (visibleRoute != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _routeFromGoogle ? 'Route data: Google Maps' : 'Route data: Geoapify',
                        style: const TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                    ),
                  if (visibleRoute != null && _routeFromGoogle &&
                      _modesFor(activities, origin).contains(RouteTransportMode.walking))
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'Walking routes are in beta. Use caution; sidewalks or pedestrian paths may be missing.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ),
                  if (_modesFor(
                    activities,
                    origin,
                  ).contains(RouteTransportMode.transit))
                    const Padding(
                      padding: EdgeInsets.only(top: 9),
                      child: Text(
                        'Transit (beta): estimates only, not live timetables.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
                const Text(
                  'Places on this map',
                  style: TextStyle(
                    color: darkTeal,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${activities.length} places · '
                  '${_selectedDay == null ? 'Routes by day' : _modeSummary(activities, origin)}',
                  style: const TextStyle(color: Colors.black54, fontSize: 12),
                ),
                const SizedBox(height: 10),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: trip.canReadExpenses ? _expensesStream : null,
                  builder: (context, expenseSnapshot) {
                    final expenses =
                        (trip.canReadExpenses
                            ? expenseSnapshot.data?.docs
                            : null) ??
                        <QueryDocumentSnapshot<Map<String, dynamic>>>[];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _placesOnMap(
                        activities,
                        visibleRoute,
                        origin,
                        expenses,
                      ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// A classic map pin with a contrasting outline and a bottom tip.
class _TripPlacePinPainter extends CustomPainter {
  const _TripPlacePinPainter(this.color);

  final MaterialColor color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 38, size.height / 48);
    const center = Offset(19, 18);
    final pin = Path()
      ..moveTo(center.dx, 46)
      ..cubicTo(15, 39, 2, 27, 2, 18)
      ..cubicTo(2, 8, 9, 2, center.dx, 2)
      ..cubicTo(29, 2, 36, 8, 36, 18)
      ..cubicTo(36, 27, 23, 39, center.dx, 46)
      ..close();
    canvas.drawShadow(pin, Colors.black26, 2, false);
    canvas.drawPath(pin, Paint()..color = color.shade100);
    canvas.drawPath(
      pin,
      Paint()
        ..color = color.shade600
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(center, 6, Paint()..color = color.shade600);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TripPlacePinPainter oldDelegate) =>
      oldDelegate.color != color;
}
