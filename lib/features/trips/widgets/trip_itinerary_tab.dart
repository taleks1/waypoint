import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../../shared/widgets/waypoint_design.dart';
import '../../saved/widgets/saved_heart_style.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:latlong2/latlong.dart';

import '../../explore/services/explore_place_service.dart';
import '../../explore/widgets/google_place_details_sheet.dart';
import '../../saved/models/saved_place.dart';
import '../../saved/services/saved_place_service.dart';
import '../models/itinerary_activity.dart';
import '../models/intercity_leg.dart';
import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import 'trip_archived_activities_section.dart';
import '../screens/ai_replanning_screen.dart';
import '../screens/whole_trip_replanning_screen.dart';
import '../services/ai_replanning_service.dart';
import '../screens/itinerary_screen.dart';
import '../screens/trip_reservations_screen.dart';
import '../services/itinerary_service.dart';
import '../services/smart_itinerary_service.dart';
import '../services/trip_service.dart';
import '../services/route_service.dart';
import 'trip_route_map.dart';
import 'trip_expense_sheet.dart';
import 'trip_timeline_widgets.dart';
import 'activity_details_sheet.dart';
import '../services/trip_route_preferences.dart';

class TripItineraryTab extends StatefulWidget {
  const TripItineraryTab({super.key, required this.trip, this.active = true, this.routePreferences, this.onDaySelected, this.selectedDay});

  final Trip trip;
  final bool active;
  final TripRoutePreferences? routePreferences;
  final ValueChanged<DateTime>? onDaySelected;
  final DateTime? selectedDay;

  @override
  State<TripItineraryTab> createState() => _TripItineraryTabState();
}

class _TripItineraryTabState extends State<TripItineraryTab> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const cream = Color(0xFFF8FAFB);

  final _itineraryService = ItineraryService();
  final _routeService = RouteService();
  final _placesService = ExplorePlaceService();
  final _savedService = SavedPlaceService();
  late final Stream<List<SavedPlace>> _savedPlacesStream;
  final Map<String, RouteLegInfo> _routeLegs = {};
  final Map<String, String> _routeErrors = {};
  final Set<String> _loadingLegs = {};
  final Set<String> _requestedDayRoutes = {};
  late final TripRoutePreferences _routePreferences;
  final Set<String> _expandedActivities = {};
  final Set<String> _updatingActivities = {};

  late final Stream<List<ItineraryActivity>> _activitiesStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _expensesStream;
  late DateTime _selectedDate;
  bool _buildingItinerary = false;

  @override
  void initState() {
    super.initState();
    _routePreferences = widget.routePreferences ?? TripRoutePreferences();
    _routePreferences.loadForTrip(widget.trip.id);
    _routePreferences.addListener(_onTransportChanged);
    _activitiesStream = _itineraryService.getActivities(widget.trip.id);
    _savedPlacesStream = _savedService.getSavedPlaces();
    _expensesStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.trip.id)
        .collection('expenses')
        .snapshots();
    _selectedDate = _validDay(widget.selectedDay ?? widget.trip.startDate);
  }

  @override
  void didUpdateWidget(covariant TripItineraryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A plan revision must refresh route data, not recreate the day picker.
    final requested = widget.selectedDay;
    if (requested != null && !DateUtils.isSameDay(oldWidget.selectedDay, requested)) {
      _selectedDate = _validDay(requested);
    } else {
      _selectedDate = _validDay(_selectedDate);
    }
    if (oldWidget.trip.planRevision != widget.trip.planRevision) {
      _clearRouteCache();
      _expandedActivities.clear();
    }
  }

  DateTime _validDay(DateTime date) {
    final day = DateUtils.dateOnly(date);
    final first = DateUtils.dateOnly(widget.trip.startDate);
    final last = DateUtils.dateOnly(widget.trip.endDate);
    return day.isBefore(first) || day.isAfter(last) ? first : day;
  }

  void _clearRouteCache() {
    _requestedDayRoutes.clear();
    _routeLegs.clear();
    _routeErrors.clear();
  }

  @override
  void dispose() {
    _routePreferences.removeListener(_onTransportChanged);
    if (widget.routePreferences == null) _routePreferences.dispose();
    _routeService.dispose();
    _placesService.dispose();
    super.dispose();
  }

  void _onTransportChanged() {
    if (mounted) setState(() {});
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

        if (!mounted) return;
        setState(() {
          for (var i = 0; i < activities.length - 1; i++) {
            final key = _routeKey(
              activities[i], activities[i + 1],
              RouteTransportMode.walking);
            if (i < route.legs.length) {
              _routeLegs[key] = route.legs[i];
              _routeErrors.remove(key);
            } else {
              _routeErrors[key] = 'Incomplete walking route';
            }
          }
        });
      } catch (_) {
        if (!mounted) return;
        // A failed batch should show "Route unavailable" rather than a
        // permanent Calculating state. Tapping Walking retries that leg.
        setState(() {
          for (var i = 0; i < activities.length - 1; i++) {
            _routeErrors[_routeKey(activities[i], activities[i + 1],
              RouteTransportMode.walking)] = 'Walking route unavailable';
          }
        });
      }
    });
  }

  Future<void> _selectTransport(ItineraryActivity from, ItineraryActivity to) async {
    final selected = await showTripTransportPicker(context,
      from: from.title, to: to.title, current: _routePreferences.modeFor(from.id, to.id));
    if (selected == null || !mounted) return;
    _routePreferences.setMode(from.id, to.id, selected);
    if (!_routeLegs.containsKey(_routeKey(from, to, selected))) {
      await _calculateLeg(from, to, selected);
    }
  }

  Future<void> _openGoogleDirections(
    ItineraryActivity from,
    ItineraryActivity to,
    RouteTransportMode mode,
  ) async {
    bool canNavigate(ItineraryActivity activity) =>
      (activity.latitude != null && activity.longitude != null) ||
      activity.googlePlaceId?.isNotEmpty == true;
    if (!canNavigate(from) || !canNavigate(to)) return;

    final travelMode = switch (mode) {
      RouteTransportMode.walking => 'walking',
      RouteTransportMode.driving => 'driving',
      RouteTransportMode.cycling => 'bicycling',
      RouteTransportMode.transit => 'transit',
    };

    String location(ItineraryActivity activity) =>
      activity.latitude != null && activity.longitude != null
        ? '${activity.latitude},${activity.longitude}'
        : activity.title == 'Google place' ? 'Google Maps place' : activity.title;
    final url = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': location(from),
      if (from.googlePlaceId?.isNotEmpty == true)
        'origin_place_id': from.googlePlaceId!,
      'destination': location(to),
      if (to.googlePlaceId?.isNotEmpty == true)
        'destination_place_id': to.googlePlaceId!,
      'travelmode': travelMode,
    });

    try {
      final opened = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          waypointNotice('Could not open Google Maps.', kind: WaypointNoticeKind.error),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Could not open Google Maps.', kind: WaypointNoticeKind.error),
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

  Future<void> _buildEmptyItinerary({bool wholeTrip = false}) async {
    if (_buildingItinerary || !widget.trip.isOwner) return;
    setState(() => _buildingItinerary = true);
    try {
      final count = wholeTrip
          ? await SmartItineraryService().generateForEmptyTrip(widget.trip.id)
          : await TripService().buildEmptyScheduledDay(widget.trip.id, _selectedDate);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Your itinerary is ready · $count places',
          kind: WaypointNoticeKind.success));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(waypointNotice(
        error is StateError ? error.message : 'Could not build itinerary. Please try again.',
        kind: WaypointNoticeKind.error));
    } finally {
      if (mounted) setState(() => _buildingItinerary = false);
    }
  }

  Future<void> _openAiAssistant() async {
    final editedDay = _selectedDate;
    final canEditDay = !editedDay.isBefore(DateUtils.dateOnly(DateTime.now()));
    final wholeTrip = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('AI Trip Assistant', style: TextStyle(color: darkTeal,
              fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined, color: teal),
              title: const Text('Improve this day'),
              subtitle: Text(canEditDay ? _dayLabel(editedDay) : 'Past days stay unchanged'),
              enabled: canEditDay,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: canEditDay ? () => Navigator.pop(sheetContext, false) : null,
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month_outlined, color: teal),
              title: const Text('Improve entire trip'),
              subtitle: const Text('Reorganize the remaining days'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.pop(sheetContext, true),
            ),
          ]),
        ),
      ),
    );
    if (!mounted || wholeTrip == null) return;
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => wholeTrip ? WholeTripReplanningScreen(trip: widget.trip)
          : AiReplanningScreen(trip: widget.trip, date: editedDay),
    ));
    if (!mounted || changed != true) return;
    setState(() {
      _selectedDate = _validDay(editedDay);
      _clearRouteCache();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      waypointNotice('AI itinerary changes saved.', kind: WaypointNoticeKind.success),
    );
  }

  void _onArchivedActivityRestored(DateTime restoredDay) {
    if (!mounted) return;
    setState(() {
      _selectedDate = _validDay(restoredDay);
      _clearRouteCache();
    });
    widget.onDaySelected?.call(_selectedDate);
  }

  Future<void> _openPlanner() async {
    if (!widget.trip.canEdit) return;
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => ItineraryScreen(
          trip: widget.trip, initialDate: _selectedDate,
        ),
      ),
    );
    if (!mounted || added != true) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        waypointNotice(
          'Place added to itinerary.',
          kind: WaypointNoticeKind.success,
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
            child: TripRouteMap(trip: widget.trip, routePreferences: _routePreferences),
          ),
        ),
      ),
    );
  }

  Future<void> _editNote(ItineraryActivity activity) async {
    if (!widget.trip.canEdit || _updatingActivities.contains(activity.id)) return;
    final result = await showActivityDetailsSheet(context,
      activity: activity, notesOnly: true);
    if (!mounted || result == null || result.description == activity.description) return;
    // Notes must not overwrite a concurrently edited name, time or position.
    await _updateActivityField(activity, {'description': result.description});
  }

  Future<void> _editDetails(ItineraryActivity activity) async {
    if (!widget.trip.canEdit || _updatingActivities.contains(activity.id)) return;
    final result = await showActivityDetailsSheet(context, activity: activity);
    if (!mounted || result == null) return;
    final fields = <String, dynamic>{
      if (result.title != activity.title) 'title': result.title,
      if (result.description != activity.description) 'description': result.description,
    };
    if (fields.isNotEmpty) {
      await _updateActivityField(activity, fields);
    }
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
        waypointNotice('Could not remove place: $error', kind: WaypointNoticeKind.error),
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
        waypointNotice('Could not update place: $error', kind: WaypointNoticeKind.error),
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
          waypointNotice('Could not open Google Maps.', kind: WaypointNoticeKind.error),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Could not open Google Maps.', kind: WaypointNoticeKind.error),
      );
    }
  }

  String _savedId(ItineraryActivity activity) {
    final googleId = activity.googlePlaceId?.trim() ?? '';
    if (googleId.isNotEmpty) return 'google_$googleId';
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
                ? SavedHeartStyle.color.withValues(alpha: 0.10)
                : const Color(0xFFEAF3F6),
          ),
          icon: Icon(
            saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: SavedHeartStyle.color,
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
                  googlePlaceId: activity.googlePlaceId,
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
                waypointNotice(
                    saved ? 'Removed from Saved Places' : 'Added to Saved Places',
                    kind: WaypointNoticeKind.success,
                  ),
              );
            } catch (_) {
              if (!mounted) return;
              ScaffoldMessenger.of(this.context).showSnackBar(
                waypointNotice('Could not update saved place.', kind: WaypointNoticeKind.error),
              );
            }
          },
        );
      },
    );
  }

  Widget _swipeCard(ItineraryActivity activity, Widget child) {
    if (activity.reservationId != null) return child;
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
          borderRadius: BorderRadius.circular(15),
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
          borderRadius: BorderRadius.circular(15),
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

  Widget _activityCard(
    ItineraryActivity activity,
    int index,
    String? cost,
  ) {
    final expanded = _expandedActivities.contains(activity.id);
    final busy = _updatingActivities.contains(activity.id);
    return TripTimelinePlaceCard(
      activity: activity,
      index: index,
      tripId: widget.trip.id,
      placesService: _placesService,
      active: widget.active,
      cost: cost,
      expanded: expanded,
      onToggle: () => setState(() {
        if (expanded) {
          _expandedActivities.remove(activity.id);
        } else {
          _expandedActivities.add(activity.id);
        }
      }),
      details: [
        if (activity.description.trim().isNotEmpty || widget.trip.canEdit)
          InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: widget.trip.canEdit ? () => _editNote(activity) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                activity.description.trim().isEmpty
                  ? 'Add notes…' : activity.description,
                maxLines: 5, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: activity.description.trim().isEmpty
                    ? muted : darkTeal,
                  fontSize: 12, height: 1.4),
              ),
            ),
          ),
        const Divider(height: 12),
        Wrap(
          spacing: 4,
          runSpacing: 1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.trip.canEdit)
              TextButton.icon(
                onPressed: busy ? null : () => _updateActivityField(
                    activity, {'visited': !activity.visited}),
                style: TextButton.styleFrom(
                  foregroundColor: teal, visualDensity: VisualDensity.compact),
                icon: Icon(activity.visited
                  ? Icons.close_rounded : Icons.check_rounded, size: 16),
                label: Text(activity.visited ? 'Undo visit' : 'Mark visited',
                  style: const TextStyle(fontSize: 12)),
              ),
            if (widget.trip.canEditExpenses)
              TextButton.icon(
                onPressed: () => _addCost(activity),
                style: TextButton.styleFrom(
                  foregroundColor: teal, visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add cost',
                  style: TextStyle(fontSize: 12)),
              ),
            if (activity.reservationId == null)
              _savedHeart(activity),
            PopupMenuButton<String>(
              tooltip: 'More activity actions',
              onSelected: (value) {
                if (value == 'notes') _editNote(activity);
                if (value == 'edit') _editDetails(activity);
                if (value == 'delete') _deleteActivity(activity);
                if (value == 'reservations') {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) =>
                      TripReservationsScreen(trip: widget.trip)));
                }
                if (value == 'details') {
                  if (activity.googlePlaceId?.isNotEmpty == true) {
                    showGooglePlaceDetails(
                      context, name: activity.title,
                      latitude: activity.latitude ?? 0,
                      longitude: activity.longitude ?? 0,
                      googleId: activity.googlePlaceId,
                      address: activity.address ?? '');
                  } else if (activity.latitude != null &&
                      activity.longitude != null) {
                    showGooglePlaceDetails(
                      context, name: activity.title,
                      latitude: activity.latitude!,
                      longitude: activity.longitude!,
                      address: activity.address ?? '');
                  } else {
                    _openGooglePlace(activity);
                  }
                }
              },
              itemBuilder: (_) => [
                if (widget.trip.canEdit)
                  const PopupMenuItem(
                    value: 'notes', child: Text('Edit notes')),
                if (widget.trip.canEdit &&
                    activity.reservationId == null)
                  const PopupMenuItem(
                    value: 'edit', child: Text('Edit place')),
                if (activity.reservationId != null)
                  const PopupMenuItem(
                    value: 'reservations',
                    child: Text('View reservations'))
                else
                  const PopupMenuItem(
                    value: 'details',
                    child: Text('Google place details')),
                if (widget.trip.canEdit &&
                    activity.reservationId == null)
                  const PopupMenuItem(
                    value: 'delete', child: Text('Remove place')),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                child: Icon(Icons.more_horiz_rounded,
                  size: 21, color: teal),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _travelRow(ItineraryActivity from, ItineraryActivity to) {
    final mode = _routePreferences.modeFor(from.id, to.id);
    final key = _routeKey(from, to, mode);
    final leg = _routeLegs[key];
    final error = _routeErrors[key];
    final missingCoordinates = from.latitude == null ||
        from.longitude == null || to.latitude == null || to.longitude == null;
    final navigable = (from.googlePlaceId?.isNotEmpty == true ||
        (from.latitude != null && from.longitude != null)) &&
      (to.googlePlaceId?.isNotEmpty == true ||
        (to.latitude != null && to.longitude != null));
    return TripTimelineTravelRow(
      mode: mode,
      label: missingCoordinates
          ? navigable ? 'Route via Google Maps' : 'Location unavailable'
          : leg != null ? '${tripTravelDuration(leg.durationSeconds)} · ${tripTravelDistance(leg.distanceMeters)}'
          : error != null ? 'Route unavailable · tap to retry'
          : 'Calculating route…',
      onSelect: navigable ? () => _selectTransport(from, to) : null,
      onDirections: navigable ? () => _openGoogleDirections(from, to, mode) : null,
    );
  }

  void _selectDay(DateTime date) {
    if (DateUtils.isSameDay(date, _selectedDate)) return;
    setState(() => _selectedDate = _validDay(date));
    widget.onDaySelected?.call(_selectedDate);
  }

  Widget _dayChip(DateTime date) {
    final selected = DateUtils.isSameDay(date, _selectedDate);
    final day = TripCitySchedule.dayNumber(widget.trip.startDate, date);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Day $day, ${_dayLabel(date)}',
      child: Material(
        color: selected ? teal : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('itinerary-day-$day'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _selectDay(date),
          child: Container(
            width: 72,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected
                ? teal : const Color(0xFFE0E8EC)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('DAY $day', style: TextStyle(
                  color: selected ? Colors.white70 : muted,
                  fontSize: 9, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(_dayLabel(date),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: selected ? Colors.white : darkTeal,
                    fontSize: 12, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cityDayPicker(TripCitySchedule schedule, int index) {
    final city = schedule.destinations[index];
    final days = schedule.datesForCity(widget.trip.startDate, index);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: PopupMenuButton<int>(
              key: const ValueKey('itinerary-city-selector'),
              tooltip: 'Choose city',
              onSelected: (selected) {
                if (selected == index) return;
                _selectDay(TripCitySchedule.dateFor(
                  widget.trip.startDate, schedule.firstDay(selected)));
              },
              itemBuilder: (context) => [
                for (var i = 0; i < schedule.destinations.length; i++)
                  PopupMenuItem<int>(
                    value: i,
                    child: Row(children: [
                      Expanded(child: Text(schedule.destinations[i].displayName,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: darkTeal,
                          fontSize: 13))),
                      if (i == index)
                        const Icon(Icons.check_rounded,
                          size: 17, color: teal),
                    ]),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFE0E8EC))),
                child: Row(children: [
                  const Icon(Icons.location_on_outlined,
                    size: 17, color: teal),
                  const SizedBox(width: 6),
                  Expanded(child: Text(city.displayName,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: darkTeal,
                      fontSize: 14, fontWeight: FontWeight.w800))),
                  const SizedBox(width: 4),
                  const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 19, color: teal),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text('${_dayLabel(days.first)} – ${_dayLabel(days.last)}',
            style: const TextStyle(color: muted,
              fontSize: 11, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        SizedBox(height: 62, child: ListView.separated(
          key: PageStorageKey('city-days-${widget.trip.id}-$index'),
          scrollDirection: Axis.horizontal,
          itemCount: days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 7),
          itemBuilder: (_, i) => _dayChip(days[i]),
        )),
      ]),
    );
  }

  List<Widget> _dayHeader(List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
      bool expensesLoaded) {
    final days = _days;
    final schedule = widget.trip.citySchedule;
    final cityIndex = schedule?.cityIndexForDay(TripCitySchedule.dayNumber(widget.trip.startDate, _selectedDate));
    return [
        if (schedule != null && cityIndex != null && schedule.destinations.length > 1)
          _cityDayPicker(schedule, cityIndex)
        else ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) => _dayChip(days[index]),
            ),
          ),
        ],
        for (final leg in IntercityLeg.forSchedule(widget.trip.citySchedule, widget.trip.startDate))
          if (DateUtils.isSameDay(leg.arrivalDate, _selectedDate))
            Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
              child: ItineraryIntercityTransfer(key: ValueKey(leg.key), trip: widget.trip, leg: leg,
                expenses: expenses, expensesLoaded: expensesLoaded)),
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
                    fontSize: 17,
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
        final canImproveDay = widget.trip.isOwner &&
            AiReplanningService.isConfigured &&
            (widget.trip.destinations.length <= 1 || widget.trip.citySchedule != null) &&
            !DateUtils.dateOnly(widget.trip.endDate).isBefore(DateUtils.dateOnly(DateTime.now()));
        final activities = ItineraryActivity.orderForDay(
          (snapshot.data ?? <ItineraryActivity>[])
              .where((item) => DateUtils.isSameDay(item.date, _selectedDate)),
        );
        final wholeTripEmpty = widget.trip.citySchedule == null &&
            widget.trip.destinations.length <= 1 &&
            (snapshot.data ?? <ItineraryActivity>[]).every((item) => item.reservationId != null);
        final canBuildEmpty = widget.trip.isOwner &&
            !DateUtils.dateOnly(_selectedDate).isBefore(DateUtils.dateOnly(DateTime.now())) &&
            (widget.trip.citySchedule != null
              ? widget.trip.destinationForDate(_selectedDate) != null
              : widget.trip.destinations.length <= 1) &&
            activities.every((activity) => activity.reservationId != null);

        if (activities.length >= 2) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final batchWalking = activities.length <= 25 &&
              activities.every((activity) =>
                activity.latitude != null && activity.longitude != null);
            if (batchWalking) _loadWalkingRoutes(activities);
            for (var i = 0; i < activities.length - 1; i++) {
              final from = activities[i], to = activities[i + 1];
              final mode = _routePreferences.modeFor(from.id, to.id);
              final key = _routeKey(from, to, mode);
              final hasCoordinates = from.latitude != null &&
                from.longitude != null &&
                to.latitude != null && to.longitude != null;
              if (hasCoordinates &&
                  (mode != RouteTransportMode.walking || !batchWalking) &&
                  !_routeLegs.containsKey(key) &&
                  !_routeErrors.containsKey(key) &&
                  !_loadingLegs.contains(key)) {
                _calculateLeg(from, to, mode);
              }
            }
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
                      child: Column(children: _dayHeader(expenses, expenseSnapshot.hasData)),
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
                      SliverToBoxAdapter(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const WaypointEmptyIllustration(icon: Icons.route_outlined),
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
                                if (canBuildEmpty) ...[
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: _buildingItinerary ? null : () => _buildEmptyItinerary(wholeTrip: wholeTripEmpty),
                                    icon: _buildingItinerary
                                        ? const SizedBox(width: 18, height: 18,
                                            child: CircularProgressIndicator(strokeWidth: 2))
                                        : const Icon(Icons.auto_awesome_rounded),
                                    label: Text(_buildingItinerary ? 'Building…' : wholeTripEmpty ? 'Build daily itinerary' : 'Generate this day'),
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
                    else ...[
                      if (canBuildEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: FilledButton.icon(
                              onPressed: _buildingItinerary ? null : () => _buildEmptyItinerary(wholeTrip: wholeTripEmpty),
                              icon: const Icon(Icons.auto_awesome_rounded),
                              label: Text(_buildingItinerary ? 'Building…' : wholeTripEmpty ? 'Build daily itinerary' : 'Generate this day'),
                            ),
                          ),
                        ),
                      SliverList(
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
                    ],
                    if (snapshot.hasData && !snapshot.hasError)
                      SliverToBoxAdapter(
                        child: TripArchivedActivitiesSection(
                          key: ValueKey('itinerary-archive-${widget.trip.id}'),
                          trip: widget.trip,
                          onRestored: _onArchivedActivityRestored,
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: (canImproveDay ? 178.0 : widget.trip.canEdit ? 125.0 : 88.0) +
                            MediaQuery.paddingOf(context).bottom,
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
                          backgroundColor: Colors.blue.shade100,
                          foregroundColor: Colors.blue.shade900,
                          shape: const CircleBorder(),
                          onPressed: _openRouteMap,
                          child: const Icon(Icons.map_outlined),
                        ),
                        if (canImproveDay) ...[
                          const SizedBox(height: 10),
                          FloatingActionButton.small(
                            heroTag: null,
                            tooltip: 'AI Trip Assistant',
                            backgroundColor: Colors.deepPurple.shade100,
                            foregroundColor: Colors.deepPurple.shade900,
                            shape: const CircleBorder(),
                            onPressed: _openAiAssistant,
                            child: const Icon(Icons.auto_awesome_rounded, size: 20),
                          ),
                        ],
                        if (widget.trip.canEdit) ...[
                          const SizedBox(height: 10),
                          FloatingActionButton.small(
                            heroTag: null,
                            tooltip: 'Add activity',
                            backgroundColor: Colors.pink.shade100,
                            foregroundColor: Colors.pink.shade900,
                            shape: const CircleBorder(),
                            onPressed: _openPlanner,
                            child: const Icon(Icons.add_rounded, size: 21),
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
