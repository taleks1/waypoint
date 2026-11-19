import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../models/trip_city_schedule.dart';
import '../services/itinerary_service.dart';
import '../services/trip_edit_plan.dart';

class ArchivedTripActivitiesScreen extends StatefulWidget {
  const ArchivedTripActivitiesScreen({super.key, required this.trip});
  final Trip trip;

  @override
  State<ArchivedTripActivitiesScreen> createState() => _ArchivedTripActivitiesScreenState();
}

class _ArchivedTripActivitiesScreenState extends State<ArchivedTripActivitiesScreen> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _cream = Color(0xFFF8FAFB);
  final _service = ItineraryService();
  late final Stream<List<ItineraryActivity>> _stream;
  String? _restoring;

  @override
  void initState() {
    super.initState();
    _stream = _service.getActivities(widget.trip.id, archived: true);
  }

  Future<void> _restore(ItineraryActivity activity) async {
    if (_restoring != null) return;
    var first = TripEditPlan.day(widget.trip.startDate);
    var last = TripEditPlan.day(widget.trip.endDate);
    final schedule = widget.trip.citySchedule;
    if (schedule != null && activity.latitude != null && activity.longitude != null) {
      final index = schedule.cityIndexForPlace(activity.latitude!, activity.longitude!);
      if (index == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This place is not in a city on your current itinerary.')));
        return;
      }
      first = TripCitySchedule.dateFor(widget.trip.startDate, schedule.firstDay(index));
      last = TripCitySchedule.dateFor(widget.trip.startDate, schedule.lastDay(index));
    }
    final original = TripEditPlan.day(activity.date);
    final chosen = await showDatePicker(
      context: context,
      initialDate: TripEditPlan.within(original, first, last) ? original : first,
      firstDate: first,
      lastDate: last,
      helpText: 'Choose a day to restore this activity',
    );
    if (!mounted || chosen == null) return;
    setState(() => _restoring = activity.id);
    try {
      await _service.restoreArchivedActivity(
        tripId: widget.trip.id, activityId: activity.id, date: chosen,
      );
      if (mounted) {
        Navigator.pop(context, TripEditPlan.day(chosen));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not restore activity: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _restoring = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(
        backgroundColor: _cream,
        foregroundColor: _dark,
        title: const Text('Archived activities'),
      ),
      body: StreamBuilder<List<ItineraryActivity>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load archived activities.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final activities = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Text(
                'Activities from earlier destinations or dates are kept here. Restoring a place keeps its original location and notes.',
                style: TextStyle(color: Color(0xFF527487), height: 1.5),
              ),
              const SizedBox(height: 16),
              if (activities.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text('No archived activities')),
                ),
              for (final activity in activities)
                Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(activity.title, style: const TextStyle(color: _dark, fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 5),
                        Text([
                          if (activity.archivedDestination != null) activity.archivedDestination!,
                          MaterialLocalizations.of(context).formatMediumDate(activity.date),
                          if (activity.visited) 'Visited',
                        ].join(' · '), style: const TextStyle(color: Color(0xFF527487), fontSize: 12)),
                        const SizedBox(height: 6),
                        Text(switch (activity.archiveReason) {
                            'destinationChanged' => 'Previous destination',
                            'AI replanning' => 'Removed during AI replanning',
                            'cityRemoved' => 'City removed from trip',
                            'cityStayShortened' => 'Outside the new city stay',
                            'fixedTimeOutsideCity' => 'Fixed time outside city stay',
                            'cityUnassigned' => 'Original city not verified',
                            _ => 'Outside current trip dates',
                          },
                          style: const TextStyle(color: _dark, fontSize: 12)),
                        if (widget.trip.canEdit)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: _restoring != null ? null : () => _restore(activity),
                              icon: const Icon(Icons.restore, color: _teal),
                              label: Text(_restoring == activity.id ? 'Restoring…' : 'Restore to a day'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
