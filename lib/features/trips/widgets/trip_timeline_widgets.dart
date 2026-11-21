import 'package:flutter/material.dart';

import '../../explore/services/explore_place_service.dart';
import '../../explore/widgets/live_place_preview.dart';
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
  Widget build(BuildContext context) => LivePlaceData(
    key: ValueKey(activity.id), name: activity.title, latitude: activity.latitude,
    longitude: activity.longitude, address: activity.address ?? '',
    googlePlaceId: activity.googlePlaceId,
    active: active && activity.reservationId == null,
    builder: (context, details, photoDetails) => _buildCard(context, details, photoDetails),
  );

  Widget _buildCard(BuildContext context, Future<Map<String, dynamic>?>? details,
      Future<Map<String, dynamic>?>? photoDetails) {
    final imageUrl = activity.imageUrl?.trim() ?? '';
    final displayCost = cost;
    return FutureBuilder<Map<String, dynamic>?>(
      future: details,
      builder: (context, snapshot) {
        final current = snapshot.data;
        final liveName = current?['name']?.toString().trim() ?? '';
        final liveAddress = current?['address']?.toString().trim() ?? '';
        final shownTitle = liveName.isNotEmpty ? liveName : activity.title;
        final shownAddress = liveAddress.isNotEmpty
          ? liveAddress : (activity.address ?? '');
        return Container(
      margin: EdgeInsets.symmetric(horizontal: horizontalInset, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: activity.visited
            ? const Color(0xFFBBDDE4) : const Color(0xFFE0E8EC)),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                key: ValueKey('itinerary-place-${activity.id}'),
                borderRadius: BorderRadius.circular(11),
                onTap: onToggle,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Stack(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LivePlacePreview(
                          details: photoDetails,
                          fallbackUrl: imageUrl,
                          fallbackImage: activity.placeId?.isNotEmpty == true && active
                            ? () => placesService.getPlaceImage(activity.placeId!)
                            : null,
                          width: 76, height: 76,
                        ),
                      ),
                      if (activity.visited)
                        Positioned(
                          left: 3, bottom: 3,
                          child: Container(
                            width: 23, height: 23,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: darkTeal,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: const Icon(Icons.check_rounded,
                              size: 15, color: Colors.white),
                          ),
                        ),
                    ]),
                    const SizedBox(width: 11),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(shownTitle, maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: darkTeal, fontSize: 14,
                            fontWeight: FontWeight.w800)),
                        const SizedBox(height: 5),
                        Text(
                          activity.category?.isNotEmpty == true
                            ? activity.category!
                            : activity.reservationId != null
                              ? 'Reservation' : 'Place',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: muted, fontSize: 11)),
                        if (activity.time.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Row(children: [
                            const Icon(Icons.schedule_outlined,
                              size: 13, color: muted),
                            const SizedBox(width: 4),
                            Expanded(child: Text(activity.time,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: muted,
                                fontSize: 11, fontWeight: FontWeight.w600))),
                          ]),
                        ],
                        if (activity.visited) ...[
                          const SizedBox(height: 5),
                          const Text('Visited', style: TextStyle(
                            color: teal, fontSize: 11,
                            fontWeight: FontWeight.w700)),
                        ],
                        // Keep required third-party credits within the card
                        // but no longer add a strip beneath the thumbnail.
                        LivePlaceCredits(details: details, photoDetails: photoDetails),
                      ],
                    )),
                    const SizedBox(width: 6),
                    Icon(expanded ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                      color: muted, size: 21),
                  ],
                ),
              ),
              if (expanded) ...[
                const SizedBox(height: 9),
                const Divider(height: 1, color: Color(0xFFE0E8EC)),
                const SizedBox(height: 7),
                LivePlaceRating(details: details),
                if (shownAddress.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.location_on_outlined,
                      size: 15, color: muted),
                    const SizedBox(width: 6),
                    Expanded(child: Text(shownAddress,
                      style: const TextStyle(color: muted, fontSize: 12))),
                  ]),
                ],
                if (activity.reservationId == null) ...[
                  const SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.schedule_outlined,
                        color: muted, size: 15),
                      const SizedBox(width: 6),
                      Expanded(child: PlaceOpeningHoursLabel(
                        key: ValueKey(activity.id),
                        tripId: tripId,
                        activityId: activity.id,
                        placeId: activity.placeId,
                        date: activity.date,
                        service: placesService,
                        active: active,
                        liveDetails: details,
                      )),
                    ],
                  ),
                ] else if (activity.time.isEmpty)
                  const Text('Reservation',
                    style: TextStyle(color: muted, fontSize: 12)),
                if (displayCost != null) ...[
                  const SizedBox(height: 6),
                  Text(displayCost, maxLines: 2,
                    style: const TextStyle(color: teal,
                      fontSize: 12, fontWeight: FontWeight.w700)),
                ],
                ...this.details,
              ],
            ],
          ),
        ),
      ),
    );
      },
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
    padding: EdgeInsets.symmetric(horizontal: horizontalInset, vertical: 5),
    child: Row(children: [
      Expanded(child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: Row(children: [
            Icon(tripTransportIcon(mode), color: teal, size: 17),
            const SizedBox(width: 6),
            Text(mode.label, style: const TextStyle(
              color: teal, fontSize: 11, fontWeight: FontWeight.w800)),
            const SizedBox(width: 5),
            Expanded(child: Text(label,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: darkTeal,
                fontSize: 11, fontWeight: FontWeight.w500))),
            if (onSelect != null)
              const Icon(Icons.keyboard_arrow_down_rounded,
                color: teal, size: 17),
          ]),
        ),
      )),
      if (onDirections != null)
        TextButton(
          onPressed: onDirections,
          style: TextButton.styleFrom(
            foregroundColor: teal,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            minimumSize: const Size(0, 28),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('Directions', style: TextStyle(fontSize: 10)),
        ),
    ]),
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
  backgroundColor: const Color(0xFFF8FAFB),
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
