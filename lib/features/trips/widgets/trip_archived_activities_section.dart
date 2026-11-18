import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import '../services/itinerary_service.dart';
import '../services/trip_edit_plan.dart';
import 'trip_ui_style.dart';

/// Inline, expandable archive at the end of the daily itinerary.
/// Only restores after the user selects a valid day; no archive page required.
class TripArchivedActivitiesSection extends StatefulWidget {
  const TripArchivedActivitiesSection({
    super.key,
    required this.trip,
    required this.onRestored,
  });

  final Trip trip;
  final ValueChanged<DateTime> onRestored;

  @override
  State<TripArchivedActivitiesSection> createState() =>
      _TripArchivedActivitiesSectionState();
}

class _TripArchivedActivitiesSectionState
    extends State<TripArchivedActivitiesSection> {
  final _service = ItineraryService();
  late Stream<List<ItineraryActivity>> _activities;
  String? _restoring;

  @override
  void initState() {
    super.initState();
    _activities = _service.getActivities(widget.trip.id, archived: true);
  }

  @override
  void didUpdateWidget(covariant TripArchivedActivitiesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) {
      _activities = _service.getActivities(widget.trip.id, archived: true);
      _restoring = null;
    }
  }

  String _reason(ItineraryActivity activity) => switch (activity.archiveReason) {
    'destinationChanged' => 'Previous destination',
    'AI replanning' => 'Removed during AI replanning',
    'cityRemoved' => 'City removed from trip',
    'cityStayShortened' => 'Outside the new city stay',
    'fixedTimeOutsideCity' => 'Fixed time outside city stay',
    'cityUnassigned' => 'Original city not verified',
    _ => 'Outside current trip dates',
  };

  Future<void> _restore(ItineraryActivity activity) async {
    if (_restoring != null || !widget.trip.canEdit) return;

    var first = TripEditPlan.day(widget.trip.startDate);
    var last = TripEditPlan.day(widget.trip.endDate);
    final schedule = widget.trip.citySchedule;
    if (schedule != null &&
        activity.latitude != null && activity.longitude != null) {
      final cityIndex = schedule.cityIndexForPlace(
        activity.latitude!, activity.longitude!);
      if (cityIndex == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(
            'This place is not in a city on your current itinerary.')));
        return;
      }
      first = TripCitySchedule.dateFor(
        widget.trip.startDate, schedule.firstDay(cityIndex));
      last = TripCitySchedule.dateFor(
        widget.trip.startDate, schedule.lastDay(cityIndex));
    }

    final original = TripEditPlan.day(activity.date);
    final chosen = await showDatePicker(
      context: context,
      initialDate: TripEditPlan.within(original, first, last)
        ? original : first,
      firstDate: first,
      lastDate: last,
      helpText: 'Restore activity to which day?',
    );
    if (!mounted || chosen == null) return;
    setState(() => _restoring = activity.id);
    try {
      await _service.restoreArchivedActivity(
        tripId: widget.trip.id,
        activityId: activity.id,
        date: chosen,
      );
      if (!mounted) return;
      widget.onRestored(TripEditPlan.day(chosen));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Activity restored to your itinerary.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not restore activity: $error')));
    } finally {
      if (mounted) setState(() => _restoring = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ItineraryActivity>>(
      stream: _activities,
      builder: (context, snapshot) {
        final items = snapshot.data ?? <ItineraryActivity>[];
        // Secondary section: don't reserve space when there is no archive.
        if (snapshot.hasData && items.isEmpty) return const SizedBox.shrink();
        if (!snapshot.hasData && !snapshot.hasError) {
          return const SizedBox.shrink();
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          decoration: TripUiStyle.card(radius: 11),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const PageStorageKey('itinerary-archived-activities'),
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            childrenPadding: const EdgeInsets.fromLTRB(11, 0, 11, 8),
            visualDensity: VisualDensity.compact,
            minTileHeight: 40,
            shape: const Border(),
            collapsedShape: const Border(),
            iconColor: TripUiStyle.accent,
            collapsedIconColor: TripUiStyle.muted,
            title: Row(children: [
              const Expanded(child: Text('Archived activities',
                style: TextStyle(color: TripUiStyle.ink,
                  fontWeight: FontWeight.w600, fontSize: 12))),
              if (snapshot.hasData)
                Text('${items.length}',
                  style: const TextStyle(
                    color: TripUiStyle.muted, fontSize: 10)),
            ]),
            children: [
              const Divider(height: 1, color: TripUiStyle.border),
              if (snapshot.hasError)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Could not load archived activities.',
                    style: TextStyle(color: TripUiStyle.muted))),
              if (!snapshot.hasError && !snapshot.hasData)
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: Center(child: CircularProgressIndicator())),
              if (snapshot.hasData && items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 13),
                  child: Text('No archived activities',
                    style: TextStyle(color: TripUiStyle.muted, fontSize: 12))),
              for (final activity in items) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(activity.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: TripUiStyle.ink, fontSize: 13,
                            fontWeight: FontWeight.w700)),
                        const SizedBox(height: 3),
                        Text([
                          if (activity.archivedDestination?.isNotEmpty == true)
                            activity.archivedDestination!,
                          _reason(activity),
                        ].join(' · '),
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: TripUiStyle.muted, fontSize: 11)),
                      ],
                    )),
                    if (widget.trip.canEdit) ...[
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _restoring == null
                          ? () => _restore(activity) : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TripUiStyle.accent,
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          visualDensity: VisualDensity.compact,
                          minimumSize: const Size(0, 32),
                        ),
                        child: Text(_restoring == activity.id
                          ? 'Restoring…' : 'Restore',
                          style: const TextStyle(fontSize: 11)),
                      ),
                    ],
                  ]),
                ),
                if (activity != items.last)
                  const Divider(height: 1, color: TripUiStyle.border),
              ],
            ],
          ),
        );
      },
    );
  }
}
