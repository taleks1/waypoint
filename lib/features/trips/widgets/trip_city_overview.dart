import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/intercity_leg.dart';
import '../models/trip.dart';
import '../models/trip_city_overview.dart';
import '../models/trip_reservation.dart';

/// The existing multi-city schedule shown as a connected, compact journey.
/// Tapping any stay or transfer still opens the appropriate itinerary day.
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
  static const _border = Color(0xFFDDEBF0);
  static const _pale = Color(0xFFE8F4F5);

  @override
  Widget build(BuildContext context) {
    final schedule = trip.citySchedule;
    if (schedule == null || schedule.destinations.length < 2) {
      return const SizedBox.shrink();
    }
    final stays = CityStayOverview.forSchedule(schedule, trip.startDate,
      activities: activities, bookings: bookings);
    final legs = IntercityLeg.forSchedule(schedule, trip.startDate);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final stay in stays) ...[
        if (stay.index > 0) _transfer(context, legs[stay.index - 1]),
        _city(context, stay, schedule.destinations[stay.index].displayName),
      ],
    ]);
  }

  Widget _marker(int number) => Container(
    width: 38, height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: _teal, shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: _teal.withValues(alpha: 0.12), blurRadius: 8,
        offset: const Offset(0, 3))]),
    child: Text('$number', style: const TextStyle(color: Colors.white,
      fontWeight: FontWeight.w900, fontSize: 15)),
  );

  Widget _city(BuildContext context, CityStayOverview stay, String title) {
    final dates = MaterialLocalizations.of(context);
    final dateRange = stay.dayCount == 1
      ? dates.formatMediumDate(stay.firstDate)
      : '${dates.formatShortDate(stay.firstDate)} – ${dates.formatShortDate(stay.lastDate)}';
    final stopCount = stay.placeCount;
    final hotels = stay.checkIns;
    final dayStart = TripOverviewDayLabel.from(trip.startDate, stay.firstDate);
    final dayEnd = TripOverviewDayLabel.from(trip.startDate, stay.lastDate);
    final daysLabel = dayStart == dayEnd ? 'Day $dayStart' : 'Days $dayStart–$dayEnd';
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 13), child: _marker(stay.index + 1)),
        const SizedBox(width: 10),
        Expanded(child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('city-overview-${stay.index}'),
            onTap: () => onDaySelected(stay.firstDate),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 13, 12, 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _border),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dark, fontSize: 16, fontWeight: FontWeight.w800))),
                  const SizedBox(width: 5),
                  const Icon(Icons.chevron_right_rounded, color: _teal, size: 21),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  const Icon(Icons.calendar_today_outlined, color: _muted, size: 13),
                  const SizedBox(width: 6),
                  Expanded(child: Text(dateRange,
                    style: const TextStyle(color: _muted, fontSize: 12))),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  _chip(Icons.event_note_rounded, daysLabel),
                  if (stopCount != null)
                    _chip(Icons.place_outlined,
                      '$stopCount ${stopCount == 1 ? 'stop' : 'stops'}'),
                ]),
                if (hotels != null && hotels.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.hotel_outlined, color: _teal, size: 16),
                      const SizedBox(width: 7),
                      Expanded(child: Text(
                        'Check-in: ${hotels.map((hotel) => hotel.title).join(' · ')}',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 12))),
                    ])),
              ]),
            ),
          ),
        )),
      ]),
    );
  }

  Widget _chip(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(color: _pale, borderRadius: BorderRadius.circular(9)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: _teal),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(color: _teal,
        fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );

  Widget _transfer(BuildContext context, IntercityLeg leg) {
    final count = bookings?.where(leg.matches).length;
    final label = [
      'Day ${leg.arrivalDay} · ${MaterialLocalizations.of(context).formatMediumDate(leg.arrivalDate)}',
      if (count != null) count == 0 ? 'No transfer booked'
        : '$count ${count == 1 ? 'booking' : 'bookings'}',
    ].join(' · ');
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      SizedBox(width: 38, child: Column(children: [
        Container(width: 2, height: 10, color: const Color(0xFF9BC7CF)),
        const Icon(Icons.alt_route_rounded, color: _teal, size: 18),
        Container(width: 2, height: 10, color: const Color(0xFF9BC7CF)),
      ])),
      const SizedBox(width: 10),
      Expanded(child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Material(color: _pale, borderRadius: BorderRadius.circular(12),
          child: InkWell(
            key: ValueKey('city-transfer-${leg.arrivalDay}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => onDaySelected(leg.arrivalDate),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                const Icon(Icons.alt_route_rounded, color: _teal, size: 20),
                const SizedBox(width: 9),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(leg.label, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dark,
                      fontWeight: FontWeight.w800, fontSize: 12)),
                  const SizedBox(height: 3),
                  Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 11)),
                ])),
                const Icon(Icons.chevron_right_rounded, size: 18, color: _teal),
              ])),
            ),
          ),
        ),
      )),
    ]);
  }
}

/// Civil-day arithmetic avoids timezone effects for multi-city trip day labels.
class TripOverviewDayLabel {
  const TripOverviewDayLabel._();

  static int from(DateTime start, DateTime date) =>
      DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays + 1;
}
