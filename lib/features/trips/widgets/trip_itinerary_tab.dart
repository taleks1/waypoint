import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:latlong2/latlong.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../screens/itinerary_screen.dart';
import '../services/itinerary_service.dart';
import '../services/route_service.dart';
import 'trip_route_map.dart';
import 'trip_expense_sheet.dart';

class TripItineraryTab extends StatefulWidget {
  const TripItineraryTab({super.key, required this.trip});

  final Trip trip;

  @override
  State<TripItineraryTab> createState() => _TripItineraryTabState();
}

class _TripItineraryTabState extends State<TripItineraryTab> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);
  static const cream = Color(0xFFF8F5EC);

  final _itineraryService = ItineraryService();
  final _routeService = RouteService();
  final Map<String, RouteLegInfo> _routeLegs = {};
  final Map<String, String> _routeErrors = {};
  final Set<String> _loadingLegs = {};
  final Set<String> _requestedDayRoutes = {};
  final Map<String, RouteTransportMode> _transportForLeg = {};

  late final Stream<List<ItineraryActivity>> _activitiesStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _expensesStream;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _activitiesStream = _itineraryService.getActivities(widget.trip.id);
    _expensesStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.trip.id)
        .collection('expenses')
        .snapshots();
    _selectedDate = DateUtils.dateOnly(widget.trip.startDate);
  }

  @override
  void dispose() {
    _routeService.dispose();
    super.dispose();
  }

  List<DateTime> get _days {
    final start = DateUtils.dateOnly(widget.trip.startDate);
    return List.generate(
      widget.trip.durationInDays,
      (index) => start.add(Duration(days: index)),
    );
  }

  String _dayLabel(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }

  String _legId(ItineraryActivity from, ItineraryActivity to) =>
      '${from.id}|${to.id}';

  String _routeKey(
    ItineraryActivity from,
    ItineraryActivity to,
    RouteTransportMode mode,
  ) => '${_legId(from, to)}|${mode.name}';

  String _distance(double meters) =>
      meters < 1000
          ? '${meters.round()} m'
          : '${(meters / 1000).toStringAsFixed(2)} km';

  String _duration(double seconds) {
    final minutes = (seconds / 60).ceil();
    if (minutes < 60) return '$minutes min';
    return '${minutes ~/ 60} hr ${minutes % 60} min';
  }

  IconData _modeIcon(RouteTransportMode mode) {
    switch (mode) {
      case RouteTransportMode.walking:
        return Icons.directions_walk_rounded;
      case RouteTransportMode.driving:
        return Icons.directions_car_rounded;
      case RouteTransportMode.cycling:
        return Icons.directions_bike_rounded;
      case RouteTransportMode.transit:
        return Icons.directions_transit_rounded;
    }
  }

  Future<void> _calculateLeg(
    ItineraryActivity from,
    ItineraryActivity to,
    RouteTransportMode mode,
  ) async {
    if (from.latitude == null ||
        from.longitude == null ||
        to.latitude == null ||
        to.longitude == null) {
      return;
    }

    final key = _routeKey(from, to, mode);
    if (_loadingLegs.contains(key)) return;

    setState(() {
      _loadingLegs.add(key);
      _routeErrors.remove(key);
    });

    try {
      final route = await _routeService.calculateRoute(
        stops: [
          LatLng(from.latitude!, from.longitude!),
          LatLng(to.latitude!, to.longitude!),
        ],
        mode: mode,
      );
      if (!mounted) return;

      setState(() {
        _routeLegs[key] = RouteLegInfo(
          distanceMeters: route.distanceMeters,
          durationSeconds: route.durationSeconds,
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _routeErrors[key] = error.toString());
    } finally {
      if (mounted) {
        setState(() => _loadingLegs.remove(key));
      }
    }
  }

  void _loadWalkingRoutes(List<ItineraryActivity> activities) {
    if (activities.length < 2 || activities.length > 25) return;
    if (activities.any(
      (activity) => activity.latitude == null || activity.longitude == null,
    )) {
      return;
    }

    final token = activities
        .map((activity) =>
            '${activity.id}:${activity.latitude}:${activity.longitude}')
        .join('|');

    if (!_requestedDayRoutes.add(token)) return;

    Future<void>(() async {
      try {
        final route = await _routeService.calculateRoute(
          stops: [
            for (final activity in activities)
              LatLng(activity.latitude!, activity.longitude!),
          ],
          mode: RouteTransportMode.walking,
        );

        if (!mounted || route.legs.length != activities.length - 1) return;

        setState(() {
          for (var i = 0; i < route.legs.length; i++) {
            _routeLegs[_routeKey(
              activities[i],
              activities[i + 1],
              RouteTransportMode.walking,
            )] = route.legs[i];
          }
        });
      } catch (_) {
        if (!mounted) return;
      }
    });
  }

  Future<void> _selectTransport(
    ItineraryActivity from,
    ItineraryActivity to,
  ) async {
    final legId = _legId(from, to);
    final current = _transportForLeg[legId] ?? RouteTransportMode.walking;

    final selected = await showModalBottomSheet<RouteTransportMode>(
      context: context,
      showDragHandle: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'How will you travel?',
                style: TextStyle(
                  color: darkTeal,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${from.title} → ${to.title}',
                style: const TextStyle(color: muted, fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              for (final mode in RouteTransportMode.values)
                ListTile(
                  leading: Icon(_modeIcon(mode), color: teal),
                  title: Text(mode.label),
                  trailing: current == mode
                      ? const Icon(Icons.check_circle_rounded, color: teal)
                      : null,
                  onTap: () => Navigator.pop(sheetContext, mode),
                ),
              const Text(
                'Public transit is an estimate, not a live timetable.',
                style: TextStyle(color: muted, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );

    if (selected == null || !mounted) return;
    setState(() => _transportForLeg[legId] = selected);

    final key = _routeKey(from, to, selected);
    if (!_routeLegs.containsKey(key)) {
      await _calculateLeg(from, to, selected);
    }
  }

  Future<void> _openGoogleDirections(
    ItineraryActivity from,
    ItineraryActivity to,
    RouteTransportMode mode,
  ) async {
    if (from.latitude == null ||
        from.longitude == null ||
        to.latitude == null ||
        to.longitude == null) {
      return;
    }

    final travelMode = switch (mode) {
      RouteTransportMode.walking => 'walking',
      RouteTransportMode.driving => 'driving',
      RouteTransportMode.cycling => 'bicycling',
      RouteTransportMode.transit => 'transit',
    };

    final url = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': from.latitude.toString() + ',' +
          from.longitude.toString(),
      'destination': to.latitude.toString() + ',' +
          to.longitude.toString(),
      'travelmode': travelMode,
    });

    try {
      final opened = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Google Maps.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  String? _activityCost(
    String activityId,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
  ) {
    final totals = <String, double>{};
    for (final expense in expenses) {
      final data = expense.data();
      if (data['activityId'] != activityId) continue;
      final currency = tripExpenseCurrency(data);
      totals.update(
        currency,
        (previous) => previous + tripExpenseAmount(data),
        ifAbsent: () => tripExpenseAmount(data),
      );
    }
    if (totals.isEmpty) return null;
    return totals.entries.map(
      (entry) => formatTripMoney(entry.value, entry.key),
    ).join(' · ');
  }

  Future<void> _addCost(ItineraryActivity activity) async {
    await showTripExpenseSheet(
      context,
      trip: widget.trip,
      activity: activity,
    );
  }

  Future<void> _openPlanner() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItineraryScreen(trip: widget.trip),
      ),
    );
  }

  void _openRouteMap() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: cream,
          appBar: AppBar(title: const Text('Trip map & route')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: TripRouteMap(trip: widget.trip),
          ),
        ),
      ),
    );
  }

  Future<void> _editNote(ItineraryActivity activity) async {
    final controller = TextEditingController(text: activity.description);
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Notes'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 5,
          minLines: 2,
          decoration: const InputDecoration(
            hintText: 'Add your notes about this place',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (updated == null || !mounted) return;
    try {
      await _itineraryService.updateActivity(
        tripId: widget.trip.id,
        activityId: activity.id,
        title: activity.title,
        time: activity.time,
        description: updated,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save note: $error')),
      );
    }
  }

  Future<void> _editTime(ItineraryActivity activity) async {
    final parts = activity.time.split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) : null;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) : null;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: hour != null && hour >= 0 && hour <= 23 ? hour : 9,
        minute: minute != null && minute >= 0 && minute <= 59 ? minute : 0,
      ),
    );

    if (picked == null || !mounted) return;

    final time =
        '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';

    try {
      await _itineraryService.updateActivity(
        tripId: widget.trip.id,
        activityId: activity.id,
        title: activity.title,
        time: time,
        description: activity.description,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save time: $error')),
      );
    }
  }

  Future<void> _deleteActivity(ItineraryActivity activity) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove this place?'),
        content: Text('Remove ${activity.title} from your itinerary?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await _itineraryService.deleteActivity(
        tripId: widget.trip.id,
        activityId: activity.id,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove place: $error')),
      );
    }
  }

  Widget _activityCard(
    ItineraryActivity activity,
    int index,
    String? cost,
  ) {
    final imageUrl = activity.imageUrl?.trim() ?? '';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EBE8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            offset: Offset(0, 3),
            blurRadius: 12,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: teal,
                  child: Text(
                    '${index + 1}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        activity.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: darkTeal,
                        ),
                      ),
                      const SizedBox(height: 5),
                      if (activity.category?.isNotEmpty == true)
                        Text(
                          activity.category!,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 12,
                          ),
                        ),
                      if (activity.address?.isNotEmpty == true) ...[
                        const SizedBox(height: 5),
                        Text(
                          activity.address!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          const Icon(Icons.schedule_rounded,
                              size: 14, color: teal),
                          const SizedBox(width: 5),
                          Text(
                            activity.time.isEmpty
                                ? 'Add time'
                                : activity.time,
                            style: const TextStyle(
                              color: teal,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 82,
                    height: 88,
                    child: imageUrl.isEmpty
                        ? const ColoredBox(
                            color: Color(0xFFEAF2EF),
                            child: Icon(
                              Icons.place_outlined,
                              color: teal,
                              size: 34,
                            ),
                          )
                        : Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: Color(0xFFEAF2EF),
                              child: Icon(Icons.place_outlined, color: teal),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            if (activity.description.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  activity.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (cost != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  cost,
                  style: const TextStyle(
                    color: teal,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFE9ECEA)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => _editNote(activity),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Notes'),
                ),
                TextButton.icon(
                  onPressed: () => _editTime(activity),
                  icon: const Icon(Icons.access_time_rounded, size: 16),
                  label: const Text('Time'),
                ),
                TextButton.icon(
                  onPressed: () => _addCost(activity),
                  icon: const Icon(Icons.attach_money_rounded, size: 18),
                  label: const Text('Add cost'),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Place actions',
                  icon: const Icon(Icons.more_horiz_rounded, color: darkTeal),
                  onSelected: (value) {
                    if (value == 'delete') _deleteActivity(activity);
                    if (value == 'edit') _openPlanner();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit in planner'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Remove place'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _travelRow(ItineraryActivity from, ItineraryActivity to) {
    final mode =
        _transportForLeg[_legId(from, to)] ?? RouteTransportMode.walking;
    final key = _routeKey(from, to, mode);
    final leg = _routeLegs[key];
    final error = _routeErrors[key];
    final missingCoordinates = from.latitude == null ||
        from.longitude == null ||
        to.latitude == null ||
        to.longitude == null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 7),
      child: InkWell(
        onTap: missingCoordinates ? null : () => _selectTransport(from, to),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              Icon(_modeIcon(mode), color: teal, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  missingCoordinates
                      ? 'Location needed for directions'
                      : _loadingLegs.contains(key)
                          ? 'Calculating ${mode.label.toLowerCase()} route…'
                          : leg != null
                              ? '${_duration(leg.durationSeconds)} · '
                                '${_distance(leg.distanceMeters)}'
                              : error != null
                                  ? 'Route unavailable · Tap to retry'
                                  : 'Tap for travel time & distance',
                  style: const TextStyle(
                    color: darkTeal,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!missingCoordinates) ...[
                const Icon(Icons.keyboard_arrow_down_rounded,
                    color: teal, size: 18),
                TextButton(
                  onPressed: () => _openGoogleDirections(from, to, mode),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    minimumSize: const Size(0, 34),
                  ),
                  child: const Text(
                    'Directions',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;

    return Column(
      children: [
        const SizedBox(height: 12),
        SizedBox(
          height: 59,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: days.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final date = days[index];
              final selected = DateUtils.isSameDay(date, _selectedDate);
              return ChoiceChip(
                showCheckmark: false,
                selected: selected,
                backgroundColor: Colors.white,
                selectedColor: teal,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : darkTeal,
                  fontWeight: FontWeight.w700,
                ),
                label: Text('Day ${index + 1}  ·  ${_dayLabel(date)}'),
                onSelected: (_) => setState(() => _selectedDate = date),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(19, 8, 19, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Daily itinerary',
                  style: TextStyle(
                    color: darkTeal,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Map and route optimization',
                onPressed: _openRouteMap,
                icon: const Icon(Icons.map_outlined, color: teal),
              ),
              FilledButton.icon(
                onPressed: _openPlanner,
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<ItineraryActivity>>(
            stream: _activitiesStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Could not load activities.'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final activities = snapshot.data!
                  .where((item) =>
                      DateUtils.isSameDay(item.date, _selectedDate))
                  .toList()
                ..sort((a, b) => a.time.compareTo(b.time));

              if (activities.length >= 2) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _loadWalkingRoutes(activities);
                });
              }

              if (activities.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.route_outlined,
                            size: 55, color: teal),
                        const SizedBox(height: 12),
                        const Text(
                          'Nothing planned for this day',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: darkTeal,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Add places to build your daily route.',
                          style: TextStyle(color: muted),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _openPlanner,
                          icon: const Icon(Icons.add),
                          label: const Text('Add activity'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _expensesStream,
                builder: (context, expenseSnapshot) {
                  final expenses = expenseSnapshot.data?.docs ??
                      <QueryDocumentSnapshot<Map<String, dynamic>>>[];
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 28),
                    itemCount: activities.length * 2 - 1,
                    itemBuilder: (context, index) {
                      final activityIndex = index ~/ 2;
                      if (index.isEven) {
                        final activity = activities[activityIndex];
                        return _activityCard(
                          activity,
                          activityIndex,
                          _activityCost(activity.id, expenses),
                        );
                      }
                      return _travelRow(
                        activities[activityIndex],
                        activities[activityIndex + 1],
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
