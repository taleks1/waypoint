import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:latlong2/latlong.dart';

import '../../explore/services/explore_place_service.dart';
import '../../saved/models/saved_place.dart';
import '../../saved/services/saved_place_service.dart';
import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../screens/itinerary_screen.dart';
import '../services/itinerary_service.dart';
import '../services/smart_itinerary_service.dart';
import '../services/route_service.dart';
import 'trip_route_map.dart';
import 'trip_expense_sheet.dart';
import 'place_opening_hours_label.dart';

class TripItineraryTab extends StatefulWidget {
  const TripItineraryTab({super.key, required this.trip, this.active = true});

  final Trip trip;
  final bool active;

  @override
  State<TripItineraryTab> createState() => _TripItineraryTabState();
}

class _TripItineraryTabState extends State<TripItineraryTab> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const cream = Color(0xFFF0F7FA);

  final _itineraryService = ItineraryService();
  final _routeService = RouteService();
  final _placesService = ExplorePlaceService();
  final _savedService = SavedPlaceService();
  late final Stream<List<SavedPlace>> _savedPlacesStream;
  final Map<String, RouteLegInfo> _routeLegs = {};
  final Map<String, String> _routeErrors = {};
  final Set<String> _loadingLegs = {};
  final Set<String> _requestedDayRoutes = {};
  final Map<String, RouteTransportMode> _transportForLeg = {};
  final Set<String> _expandedActivities = {};
  final Set<String> _updatingActivities = {};

  late final Stream<List<ItineraryActivity>> _activitiesStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _expensesStream;
  late DateTime _selectedDate;
  bool _buildingItinerary = false;

  @override
  void initState() {
    super.initState();
    _activitiesStream = _itineraryService.getActivities(widget.trip.id);
    _savedPlacesStream = _savedService.getSavedPlaces();
    _expensesStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.trip.id)
        .collection('expenses')
        .snapshots();
    _selectedDate = DateUtils.dateOnly(widget.trip.startDate);
  }

  @override
  void didUpdateWidget(covariant TripItineraryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final first = DateUtils.dateOnly(widget.trip.startDate);
    final last = DateUtils.dateOnly(widget.trip.endDate);
    if (_selectedDate.isBefore(first) || _selectedDate.isAfter(last)) {
      _selectedDate = first;
    }
  }

  @override
  void dispose() {
    _routeService.dispose();
    _placesService.dispose();
    super.dispose();
  }

  List<DateTime> get _days {
    final start = DateUtils.dateOnly(widget.trip.startDate);
    return List.generate(
      widget.trip.durationInDays,
      (index) => DateTime(start.year, start.month, start.day + index),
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
      'origin': '${from.latitude},${from.longitude}',
      'destination': '${to.latitude},${to.longitude}',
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
    if (!widget.trip.canEditExpenses) return;
    await showTripExpenseSheet(
      context,
      trip: widget.trip,
      activity: activity,
    );
  }

  Future<void> _buildEmptyItinerary() async {
    if (_buildingItinerary || !widget.trip.isOwner) return;
    setState(() => _buildingItinerary = true);
    try {
      final count = await SmartItineraryService().generateForEmptyTrip(widget.trip.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Your itinerary is ready · $count places')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        error is StateError ? error.message : 'Could not build itinerary. Please try again.')));
    } finally {
      if (mounted) setState(() => _buildingItinerary = false);
    }
  }

  Future<void> _openPlanner() async {
    if (!widget.trip.canEdit) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ItineraryScreen(trip: widget.trip, initialDate: _selectedDate),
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
    if (!widget.trip.canEdit) return;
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

  Future<void> _chooseVisitTime(ItineraryActivity activity) async {
    if (!widget.trip.canEdit) return;
    final parts = activity.time.split(':');
    final hour = parts.length == 2 ? int.tryParse(parts.first) : null;
    final minute = parts.length == 2 ? int.tryParse(parts.last) : null;
    final initial = hour != null && minute != null &&
            hour >= 0 && hour < 24 && minute >= 0 && minute < 60
        ? TimeOfDay(hour: hour, minute: minute)
        : TimeOfDay.now();
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (!mounted || picked == null) return;
    final time = '${picked.hour.toString().padLeft(2, '0')}:'
        '${picked.minute.toString().padLeft(2, '0')}';
    await _updateActivityField(activity, {
      'time': time,
      'hasManualTime': true,
      'position': activity.position,
    });
  }

  Future<void> _deleteActivity(ItineraryActivity activity) async {
    if (!widget.trip.canEdit) return;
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

  Future<void> _updateActivityField(
    ItineraryActivity activity,
    Map<String, dynamic> fields,
  ) async {
    if (!widget.trip.canEdit || _updatingActivities.contains(activity.id)) return;
    setState(() => _updatingActivities.add(activity.id));
    try {
      await FirebaseFirestore.instance
          .collection('trips')
          .doc(widget.trip.id)
          .collection('activities')
          .doc(activity.id)
          .update(fields);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update place: $error')),
      );
    } finally {
      if (mounted) setState(() => _updatingActivities.remove(activity.id));
    }
  }

  Future<void> _openGooglePlace(ItineraryActivity activity) async {
    final address = activity.address?.trim() ?? '';
    final query = [
      activity.title,
      if (address.isNotEmpty) address,
      if (widget.trip.city?.isNotEmpty == true) widget.trip.city!,
    ].join(', ');

    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });

    try {
      final opened = await launchUrl(
        uri,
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

  String _savedId(ItineraryActivity activity) {
    final id = activity.placeId?.trim() ?? '';
    return id.isNotEmpty ? id : 'activity_${widget.trip.id}_${activity.id}';
  }

  Widget _savedHeart(ItineraryActivity activity) {
    final id = _savedId(activity);
    return StreamBuilder<List<SavedPlace>>(
      stream: _savedPlacesStream,
      builder: (context, snapshot) {
        final saved = snapshot.data?.any((place) => place.id == id) ?? false;
        return IconButton(
          tooltip: saved ? 'Remove from Saved' : 'Save place',
          style: IconButton.styleFrom(
            backgroundColor: saved
                ? teal.withValues(alpha: 0.16)
                : const Color(0xFFEAF3F6),
          ),
          icon: Icon(
            saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: saved ? teal : muted,
            size: 20,
          ),
          onPressed: !snapshot.hasData ? null : () async {
            try {
              if (saved) {
                await _savedService.removePlace(id);
              } else {
                await _savedService.savePlace(SavedPlace(
                  id: id,
                  name: activity.title,
                  country: widget.trip.country ?? '',
                  imageUrl: activity.imageUrl ?? '',
                  description: [
                    activity.category ?? '',
                    activity.address ?? '',
                    activity.description,
                  ].where((value) => value.isNotEmpty).join(' • '),
                ));
              }
              if (!mounted) return;
              ScaffoldMessenger.of(this.context).showSnackBar(
                SnackBar(content: Text(saved
                    ? 'Removed from Saved Places'
                    : 'Added to Saved Places')),
              );
            } catch (_) {
              if (!mounted) return;
              ScaffoldMessenger.of(this.context).showSnackBar(
                const SnackBar(content: Text('Could not update saved place.')),
              );
            }
          },
        );
      },
    );
  }

  Widget _swipeCard(ItineraryActivity activity, Widget child) {
    return Dismissible(
      key: ValueKey('activity-${activity.id}'),
      direction: widget.trip.canEdit ? DismissDirection.horizontal : DismissDirection.none,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.38,
        DismissDirection.endToStart: 0.38,
      },
      background: Container(
        alignment: Alignment.centerLeft,
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        padding: const EdgeInsets.only(left: 22),
        decoration: BoxDecoration(
          color: teal,
          borderRadius: BorderRadius.circular(21),
        ),
        child: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Colors.white),
            SizedBox(width: 8),
            Text('Mark as visited', style: TextStyle(color: Colors.white)),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        padding: const EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: Colors.red.shade600,
          borderRadius: BorderRadius.circular(21),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('Remove', style: TextStyle(color: Colors.white)),
            SizedBox(width: 8),
            Icon(Icons.delete_outline, color: Colors.white),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          await _deleteActivity(activity);
        } else if (!activity.visited) {
          await _updateActivityField(activity, {'visited': true});
        }
        return false;
      },
      child: child,
    );
  }

  Widget _reactionButton(
    ItineraryActivity activity,
    String value,
    IconData icon,
    String tooltip,
  ) {
    final selected = activity.reaction == value;

    return IconButton(
      tooltip: tooltip,
      onPressed: !widget.trip.canEdit || _updatingActivities.contains(activity.id)
          ? null
          : () => _updateActivityField(
                activity,
                {'reaction': selected ? null : value},
              ),
      style: IconButton.styleFrom(
        backgroundColor: selected
            ? teal.withValues(alpha: 0.16)
            : const Color(0xFFEAF3F6),
      ),
      icon: Icon(
        icon,
        color: selected ? teal : muted,
        size: 20,
      ),
    );
  }

  Widget _activityCard(
    ItineraryActivity activity,
    int index,
    String? cost,
  ) {
    final imageUrl = activity.imageUrl?.trim() ?? '';
    final expanded = _expandedActivities.contains(activity.id);
    final busy = _updatingActivities.contains(activity.id);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: activity.visited
              ? const Color(0xFFBBDDE4)
              : const Color(0xFFE5EEF2),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x09000000),
            offset: Offset(0, 3),
            blurRadius: 12,
          ),
        ],
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(13),
                onTap: () => setState(() {
                  if (expanded) {
                    _expandedActivities.remove(activity.id);
                  } else {
                    _expandedActivities.add(activity.id);
                  }
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: activity.visited
                            ? const Color(0xFFE2EDF1)
                            : teal,
                        child: activity.visited
                            ? const Icon(
                                Icons.check_rounded,
                                color: darkTeal,
                                size: 20,
                              )
                            : Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activity.title,
                              style: const TextStyle(
                                color: darkTeal,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Row(
                              children: [
                                const Icon(
                                  Icons.schedule_outlined,
                                  size: 15,
                                  color: muted,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: PlaceOpeningHoursLabel(
                                    key: ValueKey(activity.id),
                                    tripId: widget.trip.id,
                                    activityId: activity.id,
                                    placeId: activity.placeId,
                                    date: activity.date,
                                    service: _placesService,
                                    active: widget.active,
                                  ),
                                ),
                              ],
                            ),
                            if (activity.time.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                'Visit at ${activity.time}',
                                style: const TextStyle(
                                  color: teal, fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            if (activity.category?.isNotEmpty == true) ...[
                              const SizedBox(height: 7),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE9F2F5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  activity.category!,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                            if (cost != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                cost,
                                maxLines: 2,
                                style: const TextStyle(
                                  color: teal,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: SizedBox(
                              width: 88,
                              height: 97,
                              child: imageUrl.isEmpty
                                  ? const ColoredBox(
                                      color: Color(0xFFE4F1F4),
                                      child: Icon(
                                        Icons.place_outlined,
                                        size: 32,
                                        color: teal,
                                      ),
                                    )
                                  : Image.network(
                                      imageUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const ColoredBox(
                                        color: Color(0xFFE4F1F4),
                                        child: Icon(
                                          Icons.place_outlined,
                                          color: teal,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          Positioned(
                            right: 2,
                            top: 2,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                expanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: darkTeal,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (expanded) ...[
                const SizedBox(height: 14),
                if (activity.address?.isNotEmpty == true)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          color: muted,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            activity.address!,
                            style: const TextStyle(
                              color: muted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: widget.trip.canEdit ? () => _editNote(activity) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Text(
                      activity.description.trim().isEmpty
                          ? (widget.trip.canEdit ? 'Add notes, links, etc.' : 'No notes')
                          : activity.description,
                      style: TextStyle(
                        color: activity.description.trim().isEmpty
                            ? muted
                            : darkTeal,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 15),
                Wrap(
                  spacing: 5,
                  runSpacing: 1,
                  children: [
                    if (widget.trip.canEdit)
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => _updateActivityField(
                                activity,
                                {'visited': !activity.visited},
                              ),
                      icon: Icon(
                        activity.visited
                            ? Icons.close_rounded
                            : Icons.check_rounded,
                        size: 17,
                      ),
                      label: Text(
                        activity.visited
                            ? 'Mark as not visited'
                            : 'Mark as visited',
                      ),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => _chooseVisitTime(activity),
                      icon: const Icon(Icons.schedule_outlined, size: 17),
                      label: Text(activity.time.isEmpty
                          ? 'Add time'
                          : 'Visit at ${activity.time}'),
                    ),
                    if (widget.trip.canEdit && activity.time.isNotEmpty)
                      TextButton.icon(
                        onPressed: busy ? null : () => _updateActivityField(
                          activity,
                          {'time': '', 'hasManualTime': false,
                            'position': activity.position},
                        ),
                        icon: const Icon(Icons.close_rounded, size: 17),
                        label: const Text('Remove time'),
                      ),
                    if (widget.trip.canEdit)
                    TextButton.icon(
                      onPressed: () => _editNote(activity),
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Notes'),
                    ),
                    if (widget.trip.canEditExpenses)
                    TextButton.icon(
                      onPressed: () => _addCost(activity),
                      icon: const Icon(Icons.attach_money_rounded, size: 18),
                      label: const Text('Add cost'),
                    ),
                    TextButton.icon(
                      onPressed: () => _openGooglePlace(activity),
                      icon: const Icon(Icons.star_outline_rounded, size: 18),
                      label: const Text('Google reviews'),
                    ),
                    if (widget.trip.canEdit)
                    PopupMenuButton<String>(
                      tooltip: 'Place actions',
                      icon: const Icon(
                        Icons.more_horiz_rounded,
                        color: darkTeal,
                      ),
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
                const SizedBox(height: 6),
                Row(
                  children: [
                    _reactionButton(
                      activity,
                      'like',
                      Icons.thumb_up_alt_rounded,
                      'Like this place',
                    ),
                    const SizedBox(width: 5),
                    _reactionButton(
                      activity,
                      'dislike',
                      Icons.thumb_down_alt_rounded,
                      'Dislike this place',
                    ),
                    const SizedBox(width: 5),
                    _savedHeart(activity),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Google reviews open in Google Maps. '
                  'Google ratings are not yet imported into Waypoint.',
                  style: TextStyle(color: muted, fontSize: 10),
                ),
              ],
            ],
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 0),
      child: InkWell(
        onTap: missingCoordinates ? null : () => _selectTransport(from, to),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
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
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

  List<Widget> _dayHeader() {
    final days = _days;
    return [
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
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ItineraryActivity>>(
      stream: _activitiesStream,
      builder: (context, snapshot) {
        final activities = (snapshot.data ?? <ItineraryActivity>[])
            .where((item) => DateUtils.isSameDay(item.date, _selectedDate))
            .toList()
          ..sort(ItineraryActivity.compareOrder);

        if (activities.length >= 2) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _loadWalkingRoutes(activities);
          });
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: widget.trip.canReadExpenses ? _expensesStream : null,
          builder: (context, expenseSnapshot) {
            final expenses = (widget.trip.canReadExpenses ? expenseSnapshot.data?.docs : null) ??
                <QueryDocumentSnapshot<Map<String, dynamic>>>[];

            return Stack(
              children: [
                CustomScrollView(
                  key: const PageStorageKey('trip-itinerary'),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(children: _dayHeader()),
                    ),
                    if (snapshot.hasError)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: Text('Could not load activities.')),
                      )
                    else if (!snapshot.hasData)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (activities.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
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
                                Text(
                                  widget.trip.canEdit
                                      ? 'Add places to build your daily route.'
                                      : 'No places have been added for this day.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: muted),
                                ),
                                if (widget.trip.isOwner && snapshot.data!.isEmpty) ...[
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: _buildingItinerary ? null : _buildEmptyItinerary,
                                    icon: _buildingItinerary
                                        ? const SizedBox(width: 18, height: 18,
                                            child: CircularProgressIndicator(strokeWidth: 2))
                                        : const Icon(Icons.auto_awesome_rounded),
                                    label: Text(_buildingItinerary ? 'Building…' : 'Build daily itinerary'),
                                  ),
                                ],
                                if (widget.trip.canEdit && snapshot.data!.isNotEmpty &&
                                    snapshot.data!.every((activity) =>
                                      activity.date.isBefore(DateUtils.dateOnly(widget.trip.startDate)) ||
                                      !activity.date.isBefore(DateTime(widget.trip.endDate.year,
                                        widget.trip.endDate.month, widget.trip.endDate.day + 1)))) ...[
                                  const SizedBox(height: 12),
                                  const Text('Your saved activities are outside the current trip dates. Change the trip dates back to see them.',
                                    textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
                                ],
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.only(
                          bottom: (widget.trip.canEdit ? 160.0 : 88.0) +
                              MediaQuery.paddingOf(context).bottom,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final activityIndex = index ~/ 2;
                              if (index.isEven) {
                                final activity = activities[activityIndex];
                                return _swipeCard(
                                  activity,
                                  _activityCard(
                                    activity,
                                    activityIndex,
                                    _activityCost(activity.id, expenses),
                                  ),
                                );
                              }
                              return _travelRow(
                                activities[activityIndex],
                                activities[activityIndex + 1],
                              );
                            },
                            childCount: activities.length * 2 - 1,
                          ),
                        ),
                      ),
                  ],
                ),
                if (widget.active)
                  Positioned(
                    right: 16,
                    bottom: 16 + MediaQuery.paddingOf(context).bottom,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FloatingActionButton(
                          heroTag: null,
                          tooltip: 'Map and route optimization',
                          backgroundColor: teal,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          onPressed: _openRouteMap,
                          child: const Icon(Icons.map_outlined),
                        ),
                        if (widget.trip.canEdit) ...[
                          const SizedBox(height: 12),
                          FloatingActionButton(
                            heroTag: null,
                            tooltip: 'Add activity',
                            backgroundColor: teal,
                            foregroundColor: Colors.white,
                            shape: const CircleBorder(),
                            onPressed: _openPlanner,
                            child: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
