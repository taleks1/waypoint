import 'package:flutter/material.dart';

import '../../explore/services/explore_place_service.dart';
import '../models/itinerary_activity.dart';
import '../services/route_service.dart';
import 'place_opening_hours_label.dart';

/// Identical place card and travel row in the itinerary and map timelines.
class TripTimelinePlaceCard extends StatelessWidget {
  const TripTimelinePlaceCard({
    super.key, required this.activity, required this.index,
    required this.tripId, required this.placesService, required this.expanded,
    required this.onToggle, this.active = true, this.cost,
    this.details = const [], this.horizontalInset = 14,
  });

  final ItineraryActivity activity;
  final int index;
  final String tripId;
  final ExplorePlaceService placesService;
  final bool expanded;
  final VoidCallback onToggle;
  final bool active;
  final String? cost;
  final List<Widget> details;
  final double horizontalInset;

  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);

  @override
  Widget build(BuildContext context) {
    final imageUrl = activity.imageUrl?.trim() ?? '';
    final displayCost = cost;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: horizontalInset, vertical: 2),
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
                onTap: onToggle,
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
                            if (activity.reservationId != null)
                              Row(children: [
                                const Icon(Icons.confirmation_number_outlined, size: 15, color: muted),
                                const SizedBox(width: 5),
                                Expanded(child: Text(
                                  activity.time.isEmpty ? 'Reservation' : 'Reservation · ${activity.time}',
                                  style: const TextStyle(color: teal, fontSize: 12, fontWeight: FontWeight.w700),
                                )),
                              ])
                            else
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
                                    tripId: tripId,
                                    activityId: activity.id,
                                    placeId: activity.placeId,
                                    date: activity.date,
                                    service: placesService,
                                    active: active,
                                  ),
                                ),
                              ],
                            ),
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
                            if (displayCost != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                displayCost,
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
              if (expanded) ...details,
            ],
          ),
        ),
      ),
    );
  }
}

IconData tripTransportIcon(RouteTransportMode mode) => switch (mode) {
  RouteTransportMode.walking => Icons.directions_walk_rounded,
  RouteTransportMode.driving => Icons.directions_car_rounded,
  RouteTransportMode.cycling => Icons.directions_bike_rounded,
  RouteTransportMode.transit => Icons.directions_transit_rounded,
};

String tripTravelDistance(double meters) => meters < 1000
    ? '${meters.round()} m' : '${(meters / 1000).toStringAsFixed(2)} km';

String tripTravelDuration(double seconds) {
  final minutes = (seconds / 60).ceil();
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} hr ${minutes % 60} min';
}

class TripTimelineTravelRow extends StatelessWidget {
  const TripTimelineTravelRow({
    super.key, required this.mode, required this.label,
    this.onSelect, this.onDirections, this.horizontalInset = 22,
  });

  final RouteTransportMode mode;
  final String label;
  final VoidCallback? onSelect;
  final VoidCallback? onDirections;
  final double horizontalInset;
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: horizontalInset),
    child: InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            Icon(tripTransportIcon(mode), color: teal, size: 19),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: const TextStyle(
              color: darkTeal, fontSize: 12, fontWeight: FontWeight.w600))),
            if (onSelect != null)
              const Icon(Icons.keyboard_arrow_down_rounded, color: teal, size: 18),
            if (onDirections != null)
              TextButton(
                onPressed: onDirections,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Directions', style: TextStyle(fontSize: 11)),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<RouteTransportMode?> showTripTransportPicker(
  BuildContext context, {
  required String from,
  required String to,
  required RouteTransportMode current,
}) => showModalBottomSheet<RouteTransportMode>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: const Color(0xFFF0F7FA),
  builder: (sheetContext) => SafeArea(
    child: SingleChildScrollView(
      key: const Key('trip-transport-picker-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('How will you travel?', style: TextStyle(
            color: Color(0xFF16425B), fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('$from → $to', textAlign: TextAlign.center, style: const TextStyle(
            color: Color(0xFF527487), fontSize: 12)),
          const SizedBox(height: 14),
          for (final mode in RouteTransportMode.values)
            ListTile(
              leading: Icon(tripTransportIcon(mode), color: const Color(0xFF087E8B)),
              title: Text(mode.label),
              trailing: current == mode
                  ? const Icon(Icons.check_circle_rounded, color: Color(0xFF087E8B)) : null,
              onTap: () => Navigator.pop(sheetContext, mode),
            ),
          const Text('Public transit is an estimate, not a live timetable.',
            textAlign: TextAlign.center, style: TextStyle(
              color: Color(0xFF527487), fontSize: 11)),
        ],
      ),
    ),
  ),
);
