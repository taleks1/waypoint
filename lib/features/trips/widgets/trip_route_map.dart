import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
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
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);
  static const int defaultVisitMinutes = 20;

  final RouteService _routeService = RouteService();
  final Map<String, int> _visitDurations = {};

  late final Stream<List<ItineraryActivity>> _activitiesStream;

  int? _selectedDay;
  int _requestNumber = 0;

  RouteTransportMode _transport = RouteTransportMode.walking;

  bool _optimizeByDistance = true;
  bool _loadingDurations = true;
  bool _calculating = false;
  bool _findingLocation = false;
  bool _useCurrentLocation = false;

  LatLng? _currentLocation;
  String? _locationError;

  CalculatedRoute? _route;
  DateTime? _routeDeparture;
  String? _routeKey;
  String? _error;

  Trip get trip => widget.trip;

  @override
  void initState() {
    super.initState();
    _activitiesStream = ItineraryService().getActivities(trip.id);
    _loadSavedDurations();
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

  bool get _isSelectedDayToday {
    final selected = _selectedDate;
    return selected != null && selected == _dayOnly(DateTime.now());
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

  String _formatMinutes(int minutes) {
    final days = minutes ~/ 1440;
    final withinDay = minutes % 1440;

    final value =
        '${(withinDay ~/ 60).toString().padLeft(2, '0')}:'
        '${(withinDay % 60).toString().padLeft(2, '0')}';

    if (days > 0) {
      return '$value (+$days day${days == 1 ? '' : 's'})';
    }

    return value;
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

  int _visitMinutes(ItineraryActivity activity) {
    return _visitDurations[activity.id] ?? defaultVisitMinutes;
  }

  Future<void> _loadSavedDurations() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('trips')
          .doc(trip.id)
          .collection('activities')
          .get();

      if (!mounted) return;

      setState(() {
        for (final document in snapshot.docs) {
          final value = document.data()['visitDurationMinutes'];

          if (value is num && value >= 5 && value <= 720) {
            _visitDurations[document.id] = value.toInt();
          }
        }

        _loadingDurations = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingDurations = false;
        });
      }

      debugPrint('Could not load visit durations: $error');
    }
  }

  Future<void> _saveVisitDuration(
    ItineraryActivity activity,
    int minutes,
  ) async {
    final previous = _visitDurations[activity.id];

    setState(() {
      _visitDurations[activity.id] = minutes;
    });

    try {
      await FirebaseFirestore.instance
          .collection('trips')
          .doc(trip.id)
          .collection('activities')
          .doc(activity.id)
          .update({'visitDurationMinutes': minutes});
    } catch (error) {
      if (!mounted) return;

      setState(() {
        if (previous == null) {
          _visitDurations.remove(activity.id);
        } else {
          _visitDurations[activity.id] = previous;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save visit duration: $error')),
      );
    }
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

    final firstTime = _parseTime(first.time);
    final secondTime = _parseTime(second.time);

    if (firstTime != null && secondTime != null) {
      final compare = firstTime.compareTo(secondTime);

      if (compare != 0) return compare;
    } else {
      final compare = first.time.compareTo(second.time);

      if (compare != 0) return compare;
    }

    return first.id.compareTo(second.id);
  }

  String _keyFor(List<ItineraryActivity> activities) {
    return '${_selectedDay ?? 'all'}|'
        '${_transport.name}|'
        '$_optimizeByDistance|'
        '${_useCurrentLocation ? _currentLocation : 'none'}|'
        '${activities.map((a) => '${a.id}:'
            '${a.date.millisecondsSinceEpoch}:'
            '${a.time}:${a.latitude}:${a.longitude}').join(';')}';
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
      final time = _parseTime(scheduled[index].time);
      final raw = scheduled[index].time;
      final group = <ItineraryActivity>[];

      while (index < scheduled.length) {
        final candidate = scheduled[index];

        final same = time != null
            ? _parseTime(candidate.time) == time
            : candidate.time == raw;

        if (!same) break;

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
    _routeDeparture = null;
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
    final departure = DateTime.now();

    setState(() {
      _calculating = true;
      _route = null;
      _routeKey = null;
      _routeDeparture = null;
      _error = null;
    });

    try {
      final stops = <LatLng>[
        if (useOrigin) _currentLocation!,
        for (final activity in activities)
          LatLng(activity.latitude!, activity.longitude!),
      ];

      final result = await _routeService.calculateRoute(
        stops: stops,
        mode: _transport,
      );

      if (!mounted || request != _requestNumber) return;

      setState(() {
        _route = result;
        _routeKey = key;
        _routeDeparture = departure;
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

  bool _hasCompleteLegs(List<ItineraryActivity> places, CalculatedRoute route) {
    final fromHere = _useCurrentLocation && _currentLocation != null;

    return route.legs.length == places.length - 1 + (fromHere ? 1 : 0);
  }

  List<String> _checkTimeConflicts(
    List<ItineraryActivity> activities,
    CalculatedRoute route,
  ) {
    final warnings = <String>[];

    if (activities.isEmpty || !_hasCompleteLegs(activities, route)) {
      return warnings;
    }

    final fromHere = _useCurrentLocation && _currentLocation != null;

    if (fromHere && _isSelectedDayToday && _routeDeparture != null) {
      final savedStart = _parseTime(activities.first.time);

      if (savedStart != null) {
        final departure = _routeDeparture!;

        final departureMinutes =
            departure.hour * 60 +
            departure.minute +
            (departure.second > 0 ? 1 : 0);

        final travel = (route.legs.first.durationSeconds / 60).ceil();

        final arrival = departureMinutes + travel;

        if (arrival > savedStart) {
          warnings.add(
            'Current location → ${activities.first.title}: '
            'estimated arrival ${_formatMinutes(arrival)}, '
            'but saved start is ${activities.first.time}.',
          );
        }
      }
    }

    final offset = fromHere ? 1 : 0;

    for (var i = 0; i < activities.length - 1; i++) {
      final first = activities[i];
      final next = activities[i + 1];

      final firstTime = _parseTime(first.time);
      final nextTime = _parseTime(next.time);

      if (firstTime == null || nextTime == null) continue;

      final visit = _visitMinutes(first);

      final travel = (route.legs[i + offset].durationSeconds / 60).ceil();

      final available = nextTime - firstTime;
      final needed = visit + travel;

      if (needed > available) {
        warnings.add(
          '${first.title} → ${next.title}: '
          '$visit min visit + $travel min travel = '
          '$needed min, but only $available min '
          'between saved times.',
        );
      }
    }

    return warnings;
  }

  Map<String, int> _suggestedStarts(
    List<ItineraryActivity> activities,
    CalculatedRoute route,
  ) {
    if (activities.isEmpty || !_hasCompleteLegs(activities, route)) {
      return {};
    }

    if (activities.any((activity) => _parseTime(activity.time) == null)) {
      return {};
    }

    final fromHere = _useCurrentLocation && _currentLocation != null;

    final offset = fromHere ? 1 : 0;
    final result = <String, int>{};

    var start = _parseTime(activities.first.time)!;

    if (fromHere && _isSelectedDayToday && _routeDeparture != null) {
      final departure = _routeDeparture!;

      final nowMinutes =
          departure.hour * 60 +
          departure.minute +
          (departure.second > 0 ? 1 : 0);

      final toFirst = (route.legs.first.durationSeconds / 60).ceil();

      start = math.max(start, nowMinutes + toFirst);
    }

    for (var i = 0; i < activities.length; i++) {
      final activity = activities[i];

      start = math.max(start, _parseTime(activity.time)!);

      result[activity.id] = start;

      if (i < activities.length - 1) {
        final visit = _visitMinutes(activity);

        final travel = (route.legs[i + offset].durationSeconds / 60).ceil();

        start += visit + travel;
      }
    }

    return result;
  }

  Widget _schedulePanel(
    List<ItineraryActivity> activities,
    CalculatedRoute route,
  ) {
    if (!_hasCompleteLegs(activities, route)) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'Geoapify did not return travel times for every '
          'segment. The schedule cannot be checked yet.',
          style: TextStyle(color: Colors.deepOrange, fontSize: 12),
        ),
      );
    }

    if (activities.any((activity) => _parseTime(activity.time) == null)) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'Use HH:mm time for each activity '
          'to check the schedule.',
          style: TextStyle(color: Colors.deepOrange, fontSize: 12),
        ),
      );
    }

    final warnings = _checkTimeConflicts(activities, route);

    final suggested = _suggestedStarts(activities, route);

    final changed = activities
        .where(
          (activity) => suggested[activity.id] != _parseTime(activity.time),
        )
        .toList();

    final finalVisitEnds = activities.isNotEmpty
        ? (suggested[activities.last.id] ?? 0) + _visitMinutes(activities.last)
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),

        const Text(
          'Schedule check',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: darkTeal,
          ),
        ),

        const SizedBox(height: 8),

        if (warnings.isEmpty)
          const Text(
            'No conflicts detected with the selected '
            'visit durations.',
            style: TextStyle(color: darkTeal, fontSize: 13),
          ),

        for (final warning in warnings)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.deepOrange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    warning,
                    style: const TextStyle(
                      color: Colors.deepOrange,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),

        if (changed.isNotEmpty) ...[
          const SizedBox(height: 8),

          const Text(
            'Suggested start times',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: darkTeal,
            ),
          ),

          const SizedBox(height: 8),

          for (final activity in changed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${activity.title}: ${activity.time} → '
                '${_formatMinutes(suggested[activity.id]!)}',
                style: const TextStyle(fontSize: 13),
              ),
            ),

          const Text(
            'Suggested times are not saved automatically.',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],

        if (finalVisitEnds >= 1440)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'The proposed schedule continues '
              'into the next day.',
              style: TextStyle(color: Colors.deepOrange, fontSize: 12),
            ),
          ),
      ],
    );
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
              Text('Saved start time: ${activity.time}'),
              Text(
                'Visit duration: '
                '${_visitMinutes(activity)} min',
              ),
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
        'Only reorders places with the same saved time. '
        'Later appointments stay later.',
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
              return _validCoordinates(activity.latitude, activity.longitude);
            }).toList();

            final scheduled = allMapped.where((activity) {
              return _selectedDay == null ||
                  _dayNumber(activity.date) == _selectedDay;
            }).toList()..sort(_compareScheduled);

            final origin = _useCurrentLocation ? _currentLocation : null;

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
              if (origin != null) origin,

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

                const SizedBox(height: 12),

                Text(
                  '${activities.length} places '
                  '${_selectedDay == null ? 'on your map' : 'on this day'}',
                  style: const TextStyle(
                    color: darkTeal,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 18),

                const Text(
                  'Plan a route',
                  style: TextStyle(
                    fontSize: 17,
                    color: darkTeal,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                _transportSelector(),
                _locationSelector(),

                if (_selectedDay != null) _routeOrderSelector(),

                const SizedBox(height: 10),

                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: teal),
                    onPressed: canRoute ? () => _showRoute(activities) : null,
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
                    label: Text(_calculating ? 'Calculating...' : 'Show Route'),
                  ),
                ),

                if (_selectedDay == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 7),
                    child: Text('Select a day to calculate a route.'),
                  )
                else if (activities.length < (fromHere ? 1 : 2))
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Text(
                      fromHere
                          ? 'Add at least one place to this day.'
                          : 'Add at least 2 places to this day.',
                    ),
                  )
                else if (activities.length > (fromHere ? 24 : 25))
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

                if (visibleRoute != null) ...[
                  const SizedBox(height: 12),

                  Container(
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
                            '${_distanceText(visibleRoute.distanceMeters)}'
                            ' • '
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

                  if (_hasCompleteLegs(activities, visibleRoute)) ...[
                    const SizedBox(height: 10),

                    if (fromHere)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          'My location → ${activities.first.title}: '
                          '${_distanceText(visibleRoute.legs.first.distanceMeters)}, '
                          '${_durationText(visibleRoute.legs.first.durationSeconds)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),

                    for (var i = 0; i < activities.length - 1; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          '${activities[i].title} → '
                          '${activities[i + 1].title}: '
                          '${_distanceText(visibleRoute.legs[i + (fromHere ? 1 : 0)].distanceMeters)}, '
                          '${_durationText(visibleRoute.legs[i + (fromHere ? 1 : 0)].durationSeconds)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],

                  _schedulePanel(activities, visibleRoute),
                ],

                if (fromHere && !_isSelectedDayToday && _selectedDay != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 9),
                    child: Text(
                      'For other trip dates, your current GPS position '
                      'is used as a starting point, but the current '
                      'clock time is not applied.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),

                if (_transport == RouteTransportMode.transit)
                  const Padding(
                    padding: EdgeInsets.only(top: 9),
                    child: Text(
                      'Transit (beta): estimates only, not live '
                      'bus/train timetables.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),

                const SizedBox(height: 16),

                const Text(
                  'Places on this map',
                  style: TextStyle(
                    color: darkTeal,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 6),

                const Text(
                  'Set a visit duration for each place '
                  '(default: 60 min). Durations are saved '
                  'in Firestore.',
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),

                const SizedBox(height: 10),

                if (activities.isEmpty)
                  const Text('No places added for this day yet.'),

                for (var i = 0; i < activities.length; i++)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: teal,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      title: Text(activities[i].title),
                      subtitle: Text(
                        '${_selectedDay == null ? 'Day ${_dayNumber(activities[i].date)} • ' : ''}'
                        '${activities[i].time} • '
                        'Visit ${_visitMinutes(activities[i])} min',
                      ),
                      trailing: PopupMenuButton<int>(
                        enabled: !_loadingDurations,
                        tooltip: 'Visit duration',
                        icon: const Icon(Icons.timer_outlined, color: teal),
                        onSelected: (minutes) {
                          _saveVisitDuration(activities[i], minutes);
                        },
                        itemBuilder: (_) => [
                          for (final minutes in [
                            10,
                            15,
                            20,
                            30,
                            45,
                            60,
                            90,
                            120,
                          ])
                            PopupMenuItem<int>(
                              value: minutes,
                              child: Text('$minutes minutes'),
                            ),
                        ],
                      ),
                      onTap: () {
                        _showPlaceDetails(activities[i]);
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
