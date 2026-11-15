import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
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
import '../screens/archived_trip_activities_screen.dart';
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
      final count = widget.trip.citySchedule != null
          ? await TripService().buildEmptyScheduledDay(widget.trip.id, _selectedDate)
          : await SmartItineraryService().generateForEmptyTrip(widget.trip.id);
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
      const SnackBar(content: Text('AI itinerary changes saved.')),
    );
  }

  Future<void> _openArchivedActivities() async {
    final restoredDay = await Navigator.push<DateTime>(
      context,
      MaterialPageRoute(builder: (_) => ArchivedTripActivitiesScreen(trip: widget.trip)),
    );
    if (!mounted || restoredDay == null) return;
    setState(() {
      _selectedDate = _validDay(restoredDay);
      _clearRouteCache();
    });
    widget.onDaySelected?.call(_selectedDate);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Activity restored to your itinerary.')),
    );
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
            if (activity.reservationId != null)
              TextButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => TripReservationsScreen(trip: widget.trip),
                )),
                icon: const Icon(Icons.confirmation_number_outlined, size: 18),
                label: const Text('View reservations'),
              )
            else
              TextButton.icon(
                onPressed: () => activity.latitude != null && activity.longitude != null
                  ? showGooglePlaceDetails(context, name: activity.title, latitude: activity.latitude!,
                      longitude: activity.longitude!, address: activity.address ?? '')
                  : _openGooglePlace(activity),
                icon: const Icon(Icons.star_outline_rounded, size: 18),
                label: const Text('Google place details'),
              ),
            if (widget.trip.canEdit && activity.reservationId == null)
            PopupMenuButton<String>(
              tooltip: 'Place actions',
              icon: const Icon(
                Icons.more_horiz_rounded,
                color: darkTeal,
              ),
              onSelected: (value) {
                if (value == 'delete') _deleteActivity(activity);
                if (value == 'edit') _editDetails(activity);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: Text('Edit details'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Remove place'),
                ),
              ],
            ),
          ],
        ),
        if (activity.reservationId == null) ...[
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
            'Google place details are loaded on request. Ratings and hours are not saved in your itinerary.',
            style: TextStyle(color: muted, fontSize: 10),
          ),
        ],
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
    return TripTimelineTravelRow(
      mode: mode,
      label: missingCoordinates ? 'Location needed for directions'
          : _loadingLegs.contains(key) ? 'Calculating ${mode.label.toLowerCase()} route…'
          : leg != null ? '${tripTravelDuration(leg.durationSeconds)} · ${tripTravelDistance(leg.distanceMeters)}'
          : error != null ? 'Route unavailable · Tap to retry'
          : 'Tap for travel time & distance',
      onSelect: missingCoordinates ? null : () => _selectTransport(from, to),
      onDirections: missingCoordinates ? null : () => _openGoogleDirections(from, to, mode),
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
    return ChoiceChip(
      showCheckmark: false,
      selected: selected,
      backgroundColor: Colors.white,
      selectedColor: teal,
      labelStyle: TextStyle(color: selected ? Colors.white : darkTeal, fontWeight: FontWeight.w700),
      label: Text('Day $day · ${_dayLabel(date)}'),
      onSelected: (_) => _selectDay(date),
    );
  }

  Widget _cityDayPicker(TripCitySchedule schedule, int index) {
    final city = schedule.destinations[index];
    final days = schedule.datesForCity(widget.trip.startDate, index);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Cities', style: TextStyle(color: darkTeal, fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Wrap(spacing: 7, runSpacing: 4, children: [
          for (var i = 0; i < schedule.destinations.length; i++)
            ChoiceChip(
              showCheckmark: false,
              selected: i == index,
              backgroundColor: Colors.white,
              selectedColor: teal,
              avatar: Icon(Icons.location_on_outlined, size: 16,
                color: i == index ? Colors.white : teal),
              label: Text(schedule.destinations[i].city,
                style: TextStyle(color: i == index ? Colors.white : darkTeal, fontWeight: FontWeight.w700)),
              onSelected: (_) {
                if (i != index) {
                  _selectDay(TripCitySchedule.dateFor(widget.trip.startDate, schedule.firstDay(i)));
                }
              },
            ),
        ]),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE0EBEF))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.calendar_month_outlined, color: teal, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(city.displayName, style: const TextStyle(color: darkTeal, fontWeight: FontWeight.w800, fontSize: 16)),
                Text('${_dayLabel(days.first)} – ${_dayLabel(days.last)} · ${days.length} ${days.length == 1 ? 'day' : 'days'}',
                  style: const TextStyle(color: muted, fontSize: 12)),
              ])),
            ]),
            const SizedBox(height: 9),
            // Wrap short stays so a day opened from Overview is always visible.
            if (days.length <= 7)
              Wrap(spacing: 6, runSpacing: 2, children: [for (final date in days) _dayChip(date)])
            else
              SizedBox(height: 52, child: ListView.separated(
                key: ValueKey('city-days-$index'),
                scrollDirection: Axis.horizontal,
                itemCount: days.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => _dayChip(days[i]),
              )),
          ]),
        ),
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
            height: 59,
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
        final canImproveDay = widget.trip.isOwner &&
            AiReplanningService.isConfigured &&
            (widget.trip.destinations.length <= 1 || widget.trip.citySchedule != null) &&
            !DateUtils.dateOnly(widget.trip.endDate).isBefore(DateUtils.dateOnly(DateTime.now()));
        final activities = ItineraryActivity.orderForDay(
          (snapshot.data ?? <ItineraryActivity>[])
              .where((item) => DateUtils.isSameDay(item.date, _selectedDate)),
        );
        final canBuildEmpty = widget.trip.isOwner &&
            (widget.trip.citySchedule != null
              ? !DateUtils.dateOnly(_selectedDate).isBefore(DateUtils.dateOnly(DateTime.now())) &&
                  widget.trip.destinationForDate(_selectedDate) != null &&
                  activities.every((activity) => activity.reservationId != null)
              : widget.trip.destinations.length <= 1 &&
                  (snapshot.data ?? <ItineraryActivity>[]).every((activity) => activity.reservationId != null));

        if (activities.length >= 2) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _loadWalkingRoutes(activities);
            for (var i = 0; i < activities.length - 1; i++) {
              final from = activities[i], to = activities[i + 1];
              final mode = _routePreferences.modeFor(from.id, to.id);
              final key = _routeKey(from, to, mode);
              if (mode != RouteTransportMode.walking &&
                  !_routeLegs.containsKey(key) && !_routeErrors.containsKey(key) &&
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
                                if (canBuildEmpty) ...[
                                  const SizedBox(height: 16),
                                  FilledButton.icon(
                                    onPressed: _buildingItinerary ? null : _buildEmptyItinerary,
                                    icon: _buildingItinerary
                                        ? const SizedBox(width: 18, height: 18,
                                            child: CircularProgressIndicator(strokeWidth: 2))
                                        : const Icon(Icons.auto_awesome_rounded),
                                    label: Text(_buildingItinerary ? 'Building…' : widget.trip.citySchedule != null
                                      ? 'Generate this day' : 'Build daily itinerary'),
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
                              onPressed: _buildingItinerary ? null : _buildEmptyItinerary,
                              icon: const Icon(Icons.auto_awesome_rounded),
                              label: Text(_buildingItinerary ? 'Building…' : widget.trip.citySchedule != null
                                      ? 'Generate this day' : 'Build daily itinerary'),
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
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                          child: Center(
                            child: TextButton.icon(
                              onPressed: _openArchivedActivities,
                              icon: const Icon(Icons.archive_outlined, size: 18),
                              label: const Text('Archived activities'),
                            ),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: (canImproveDay ? 224.0 : widget.trip.canEdit ? 156.0 : 88.0) +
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
                          backgroundColor: teal,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          onPressed: _openRouteMap,
                          child: const Icon(Icons.map_outlined),
                        ),
                        if (canImproveDay) ...[
                          const SizedBox(height: 12),
                          FloatingActionButton(
                            heroTag: null,
                            tooltip: 'AI Trip Assistant',
                            backgroundColor: teal,
                            foregroundColor: Colors.white,
                            shape: const CircleBorder(),
                            onPressed: _openAiAssistant,
                            child: const Icon(Icons.auto_awesome_rounded),
                          ),
                        ],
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
