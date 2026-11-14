import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/trip.dart';
import '../models/itinerary_activity.dart';
import '../services/itinerary_service.dart';
import '../services/route_service.dart';

class TripRouteMap extends StatefulWidget {
  final Trip trip;

  const TripRouteMap({super.key, required this.trip});

  @override
  State<TripRouteMap> createState() => _TripRouteMapState();
}

class _TripRouteMapState extends State<TripRouteMap> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF0F7FA);

  final RouteService _routeService = RouteService();
  final Map<String, Future<CalculatedRoute>> _timelineRoutes = {};

  late final Stream<List<ItineraryActivity>> _activitiesStream;

  int? _selectedDay;
  int _requestNumber = 0;

  RouteTransportMode _transport = RouteTransportMode.walking;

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
    _activitiesStream = ItineraryService().getActivities(trip.id);
  }

  @override
  void dispose() {
    _routeService.dispose();
    super.dispose();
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
        '${_transport.name}|'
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
      final day = _dayOnly(scheduled[index].date);
      final time = _parseTime(scheduled[index].time);
      final raw = scheduled[index].time;
      final group = <ItineraryActivity>[];

      while (index < scheduled.length) {
        final candidate = scheduled[index];

        final same = time != null
            ? _parseTime(candidate.time) == time
            : candidate.time == raw;

        if (!same || _dayOnly(candidate.date) != day) break;

        group.add(candidate);
        index++;
      }

      final start = result.isNotEmpty
          ? LatLng(result.last.latitude!, result.last.longitude!)
          : origin;

      final end = index < scheduled.length
          ? LatLng(scheduled[index].latitude!, scheduled[index].longitude!)
          : null;

      result.addAll(_bestGroup(group, start, end));
    }

    return result;
  }

  void _clearRoute() {
    _requestNumber++;
    _route = null;
    _routeKey = null;
    _error = null;
    _calculating = false;
  }

  Future<void> _showRoute(List<ItineraryActivity> activities) async {
    final useOrigin = _useCurrentLocation && _currentLocation != null;

    if (_selectedDay == null ||
        activities.length < (useOrigin ? 1 : 2) ||
        activities.length > (useOrigin ? 24 : 25) ||
        _calculating ||
        _findingLocation) {
      return;
    }

    final request = ++_requestNumber;
    final key = _keyFor(activities);
    final retry = _error != null;

    setState(() {
      _calculating = true;
      _route = null;
      _routeKey = null;
      _error = null;
    });

    try {
      final stops = <LatLng>[
        if (useOrigin) _currentLocation!,
        for (final activity in activities)
          LatLng(activity.latitude!, activity.longitude!),
      ];

      if (retry) _timelineRoutes.remove(_timelineKey(stops, _transport));
      final result = await _routeFor(stops, _transport);

      if (!mounted || request != _requestNumber) return;

      setState(() {
        _route = result;
        _routeKey = key;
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
                label: Text('Day $day'),
                selected: _selectedDay == day,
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

  Widget _transportSelector() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: RouteTransportMode.values.map((mode) {
          final icon = switch (mode) {
            RouteTransportMode.walking => Icons.directions_walk,
            RouteTransportMode.driving => Icons.directions_car,
            RouteTransportMode.cycling => Icons.directions_bike,
            RouteTransportMode.transit => Icons.directions_transit,
          };

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17),
                  const SizedBox(width: 5),
                  Text(mode.label),
                ],
              ),
              selected: _transport == mode,
              onSelected: (_) {
                setState(() {
                  _transport = mode;
                  _clearRoute();
                });
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _routeOrderSelector() {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: const Text('Optimize nearby places'),
      subtitle: const Text(
        'Reorders nearby places without a time, while keeping manually timed stops in place.',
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

        const Text(
          'Your GPS location is sent to Geoapify for '
          'routing and is not saved to Firestore.',
          style: TextStyle(color: Colors.black54, fontSize: 11),
        ),
      ],
    );
  }


  String _timelineKey(List<LatLng> stops, RouteTransportMode mode) =>
      '${mode.name}:${stops.map((p) => '${p.latitude},${p.longitude}').join('|')}';

  Future<CalculatedRoute> _routeFor(List<LatLng> stops, RouteTransportMode mode) =>
      _timelineRoutes.putIfAbsent(_timelineKey(stops, mode), () =>
          _routeService.calculateRoute(stops: stops, mode: mode));

  IconData _travelIcon(RouteTransportMode mode) => switch (mode) {
    RouteTransportMode.walking => Icons.directions_walk,
    RouteTransportMode.driving => Icons.directions_car,
    RouteTransportMode.cycling => Icons.directions_bike,
    RouteTransportMode.transit => Icons.directions_transit,
  };

  Future<void> _directions(LatLng from, LatLng to, RouteTransportMode mode) async {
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

  Widget _dayTimeline(List<ItineraryActivity> places, {
    required RouteTransportMode mode,
    required int firstNumber,
    LatLng? origin,
    CalculatedRoute? calculated,
  }) {
    final stops = <LatLng>[
      ?origin,
      for (final place in places) LatLng(place.latitude!, place.longitude!),
    ];
    final canCalculate = stops.length >= 2 && stops.length <= 25;
    return FutureBuilder<CalculatedRoute>(
      key: ValueKey('$firstNumber:${_timelineKey(stops, mode)}'),
      future: canCalculate && calculated == null ? _routeFor(stops, mode) : null,
      builder: (context, snapshot) {
        final route = calculated ?? (snapshot.connectionState == ConnectionState.done ? snapshot.data : null);
        String label(int index) {
          if (route != null && route.legs.length == stops.length - 1) {
            final leg = route.legs[index];
            return '${_durationText(leg.durationSeconds)} · ${_distanceText(leg.distanceMeters)}';
          }
          if (!canCalculate) return 'Open directions';
          if (snapshot.hasError || route != null) return 'Route unavailable';
          return 'Calculating ${mode.label.toLowerCase()} route…';
        }
        Widget leg(int index) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 0, 2),
          child: Row(children: [
            Container(width: 2, height: 38, color: const Color(0xFFBBDDE4)),
            const SizedBox(width: 16),
            Icon(_travelIcon(mode), color: teal, size: 19),
            const SizedBox(width: 8),
            Expanded(child: Text(label(index), style: const TextStyle(
              color: darkTeal, fontSize: 12, fontWeight: FontWeight.w600))),
            if (snapshot.hasError)
              IconButton(tooltip: 'Retry route',
                onPressed: () => setState(() => _timelineRoutes.remove(_timelineKey(stops, mode))),
                icon: const Icon(Icons.refresh_rounded, color: teal, size: 18)),
            TextButton(
              onPressed: () => _directions(stops[index], stops[index + 1], mode),
              child: const Text('Directions', style: TextStyle(fontSize: 11)),
            ),
          ]),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (origin != null && places.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('My current location', style: TextStyle(
                  color: darkTeal, fontWeight: FontWeight.w600))),
              leg(0),
            ],
            for (var i = 0; i < places.length; i++) ...[
              Card(
                color: Colors.white, elevation: 0,
                margin: const EdgeInsets.symmetric(vertical: 3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFFE0EBEF))),
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: teal,
                    child: Text('${firstNumber + i}', style: const TextStyle(color: Colors.white))),
                  title: Text(places[i].title, style: const TextStyle(
                    color: darkTeal, fontWeight: FontWeight.w700)),
                  subtitle: Text(places[i].address?.trim().isNotEmpty == true
                      ? places[i].address! : places[i].category ?? 'Place',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded, color: teal),
                  onTap: () => _showPlaceDetails(places[i]),
                ),
              ),
              if (i < places.length - 1) leg(i + (origin == null ? 0 : 1)),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _placesOnMap(List<ItineraryActivity> activities,
      CalculatedRoute? visibleRoute, LatLng? origin) {
    if (activities.isEmpty) return [const Text('No places added for this day yet.')];
    if (_selectedDay != null) {
      return [_dayTimeline(activities, mode: _transport, firstNumber: 1,
        origin: origin, calculated: visibleRoute)];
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
          child: Text('Day ${entry.key} · ${_formatDate(entry.value.first.date)}',
            style: const TextStyle(color: darkTeal, fontWeight: FontWeight.w700))),
        _dayTimeline(entry.value, mode: RouteTransportMode.walking, firstNumber: number),
        const SizedBox(height: 10),
      ]);
      number += entry.value.length;
    }
    return widgets;
  }

  Marker _placeMarker(ItineraryActivity activity, int number) {
    return Marker(
      point: LatLng(activity.latitude!, activity.longitude!),
      width: 48,
      height: 52,
      alignment: Alignment.bottomCenter,
      child: GestureDetector(
        onTap: () => _showPlaceDetails(activity),
        child: Tooltip(
          message: activity.title,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: teal,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Icon(Icons.arrow_drop_down, color: teal, size: 14),
            ],
          ),
        ),
      ),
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
              return day >= 1 && day <= _daysCount &&
                  _validCoordinates(activity.latitude, activity.longitude);
            }).toList();

            final scheduled = allMapped.where((activity) {
              return _selectedDay == null ||
                  _dayNumber(activity.date) == _selectedDay;
            }).toList()..sort(_compareScheduled);

            final origin = _selectedDay != null && _useCurrentLocation ? _currentLocation : null;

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

            final visibleRoute = _routeKey == _keyFor(activities)
                ? _route
                : null;

            final fromHere = origin != null;

            final markers = <Marker>[
              if (destination != null)
                Marker(
                  point: destination,
                  width: 44,
                  height: 48,
                  alignment: Alignment.bottomCenter,
                  child: Tooltip(
                    message: trip.destination,
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.blueAccent,
                      size: 44,
                    ),
                  ),
                ),

              if (origin != null)
                Marker(
                  point: origin,
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  child: const Tooltip(
                    message: 'You are here',
                    child: Icon(
                      Icons.my_location,
                      size: 37,
                      color: Colors.deepOrange,
                    ),
                  ),
                ),

              for (var i = 0; i < activities.length; i++)
                _placeMarker(activities[i], i + 1),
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

            final mapKey =
                '${_selectedDay ?? 'all'}:'
                '${activities.map((a) => '${a.id}:${a.latitude}:${a.longitude}').join('|')}:'
                '${visibleRoute?.distanceMeters ?? 0}:'
                '${_transport.name}:$origin';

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
                    child: FlutterMap(
                      key: ValueKey(mapKey),
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 13,
                        initialCameraFit: cameraFit,
                        minZoom: 3,
                        maxZoom: 18,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/'
                              '{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.waypoint',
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
                ),


                const SizedBox(height: 16),
                if (_selectedDay != null) ...[
                  const Text('Plan a route', style: TextStyle(
                    fontSize: 17, color: darkTeal, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  _transportSelector(),
                  _locationSelector(),
                  _routeOrderSelector(),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: teal),
                      onPressed: canRoute ? () => _showRoute(activities) : null,
                      icon: _calculating
                          ? const SizedBox(height: 17, width: 17,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.route),
                      label: Text(_calculating ? 'Calculating...' : 'Show Route'),
                    ),
                  ),
                  if (activities.length < (fromHere ? 1 : 2))
                    const Padding(padding: EdgeInsets.only(top: 7),
                      child: Text('Add more places to calculate a route.')),
                  if (activities.length > (fromHere ? 24 : 25))
                    const Padding(padding: EdgeInsets.only(top: 7),
                      child: Text('Too many stops for one route.')),
                  if (_error != null)
                    Padding(padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
                  if (visibleRoute != null)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: teal.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        const Icon(Icons.route, color: teal),
                        const SizedBox(width: 12),
                        Expanded(child: Text(
                          '${_distanceText(visibleRoute.distanceMeters)} · '
                          '${_durationText(visibleRoute.durationSeconds)}',
                          style: const TextStyle(color: darkTeal, fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  if (_transport == RouteTransportMode.transit)
                    const Padding(padding: EdgeInsets.only(top: 9),
                      child: Text('Transit (beta): estimates only, not live timetables.',
                        style: TextStyle(fontSize: 12, color: Colors.black54))),
                  const SizedBox(height: 20),
                ],
                const Text('Places on this map', style: TextStyle(
                  color: darkTeal, fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('${activities.length} places · '
                  '${_selectedDay == null ? 'Walking routes by day' : _transport.label}',
                  style: const TextStyle(color: Colors.black54, fontSize: 12)),
                const SizedBox(height: 10),
                ..._placesOnMap(activities, visibleRoute, origin),
              ],
            );
          },
        ),
      ],
    );
  }
}
