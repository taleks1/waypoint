import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/intercity_leg.dart';
import '../models/trip.dart';
import '../models/trip_city_overview.dart';
import '../models/trip_reservation.dart';

class TripCityOverview extends StatelessWidget {
  const TripCityOverview({super.key, required this.trip, this.activities,
    this.bookings, required this.onDaySelected});

  final Trip trip;
  final List<ItineraryActivity>? activities;
  final List<TripReservation>? bookings;
  final ValueChanged<DateTime> onDaySelected;

  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _border = Color(0xFFE0EBEF);

  @override
  Widget build(BuildContext context) {
    final schedule = trip.citySchedule;
    if (schedule == null || schedule.destinations.length < 2) return const SizedBox.shrink();
    final stays = CityStayOverview.forSchedule(schedule, trip.startDate,
      activities: activities, bookings: bookings);
    final legs = IntercityLeg.forSchedule(schedule, trip.startDate);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final stay in stays) ...[
        if (stay.index > 0)
          _transfer(context, legs[stay.index - 1]),
        _city(context, stay, schedule.destinations[stay.index].displayName),
      ],
    ]);
  }

  Widget _city(BuildContext context, CityStayOverview stay, String title) {
    final dates = MaterialLocalizations.of(context);
    final dateRange = stay.dayCount == 1 ? dates.formatMediumDate(stay.firstDate) :
      '${dates.formatShortDate(stay.firstDate)} – ${dates.formatShortDate(stay.lastDate)}';
    final hotels = stay.checkIns;
    return Card(
      margin: EdgeInsets.zero, elevation: 0, color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: _border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('city-overview-${stay.index}'),
        onTap: () => onDaySelected(stay.firstDate),
        child: Padding(padding: const EdgeInsets.all(14), child: Row(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 42, height: 42, alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFFD7EDF1), borderRadius: BorderRadius.circular(12)),
              child: Text('${stay.index + 1}', style: const TextStyle(color: _teal, fontWeight: FontWeight.w900, fontSize: 19))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: _dark, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text(dateRange, style: const TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 7),
              Text('${stay.dayCount} ${stay.dayCount == 1 ? 'day' : 'days'}'
                '${stay.placeCount == null ? '' : ' · ${stay.placeCount} planned stops'}',
                style: const TextStyle(color: _teal, fontWeight: FontWeight.w700, fontSize: 12)),
              if (hotels != null && hotels.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 7), child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.hotel_outlined, color: _muted, size: 16),
                    const SizedBox(width: 6),
                    Expanded(child: Text('Check-in: ${hotels.map((hotel) => hotel.title).join(' · ')}',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12))),
                  ],
                )),
            ])),
            const SizedBox(width: 5),
            const Icon(Icons.chevron_right_rounded, color: _teal),
          ],
        )),
      ),
    );
  }

  Widget _transfer(BuildContext context, IntercityLeg leg) {
    final count = bookings?.where(leg.matches).length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      child: InkWell(
        key: ValueKey('city-transfer-${leg.arrivalDay}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => onDaySelected(leg.arrivalDate),
        child: Padding(padding: const EdgeInsets.all(8), child: Row(children: [
          const Icon(Icons.alt_route_rounded, color: _teal, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(leg.label, style: const TextStyle(color: _dark, fontWeight: FontWeight.w700, fontSize: 13)),
            Text('Day ${leg.arrivalDay} · ${MaterialLocalizations.of(context).formatMediumDate(leg.arrivalDate)}'
              '${count == null ? '' : count == 0 ? ' · No booking' : ' · $count ${count == 1 ? 'booking' : 'bookings'}'}',
              style: const TextStyle(color: _muted, fontSize: 11)),
          ])),
          const Icon(Icons.chevron_right_rounded, color: _teal, size: 18),
        ])),
      ),
    );
  }
}
