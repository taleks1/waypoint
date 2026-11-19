import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/intercity_leg.dart';
import '../models/trip.dart';
import '../models/trip_city_overview.dart';
import '../models/trip_reservation.dart';
import 'trip_ui_style.dart';

/// A minimal, connected multi-city timeline. The existing day navigation,
/// check-in details and transfer actions are preserved.
class TripCityOverview extends StatelessWidget {
  const TripCityOverview({
    super.key, required this.trip, this.activities,
    this.bookings, required this.onDaySelected,
  });

  final Trip trip;
  final List<ItineraryActivity>? activities;
  final List<TripReservation>? bookings;
  final ValueChanged<DateTime> onDaySelected;

  static const _teal = TripUiStyle.accent;
  static const _dark = TripUiStyle.ink;
  static const _muted = TripUiStyle.muted;
  static const _line = TripUiStyle.border;

  @override
  Widget build(BuildContext context) {
    final schedule = trip.citySchedule;
    if (schedule == null || schedule.destinations.length < 2) {
      return const SizedBox.shrink();
    }
    final stays = CityStayOverview.forSchedule(
      schedule, trip.startDate, activities: activities, bookings: bookings);
    final legs = IntercityLeg.forSchedule(schedule, trip.startDate);
    return Container(
      decoration: TripUiStyle.card(),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final stay in stays) ...[
          if (stay.index > 0) _transfer(context, legs[stay.index - 1]),
          _city(
            context, stay, schedule.destinations[stay.index].displayName,
            isLast: stay.index == stays.length - 1,
          ),
        ],
      ]),
    );
  }

  Widget _rail({bool transfer = false, bool isLast = false}) => SizedBox(
    width: 20,
    child: Stack(children: [
      if (!isLast)
        Positioned(left: 9, top: transfer ? 0 : 14, bottom: 0,
          child: Container(width: 2, color: _line)),
      if (transfer)
        Positioned(left: 9, top: 0, bottom: 0,
          child: Container(width: 2, color: _line)),
      if (!transfer)
        Positioned(left: 4, top: 4,
          child: Container(width: 12, height: 12,
            decoration: BoxDecoration(
              color: _teal, shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ))),
    ]),
  );

  Widget _city(BuildContext context, CityStayOverview stay, String title,
      {required bool isLast}) {
    final locale = MaterialLocalizations.of(context);
    final dateRange = stay.dayCount == 1
      ? locale.formatMediumDate(stay.firstDate)
      : '${locale.formatShortDate(stay.firstDate)} – ${locale.formatShortDate(stay.lastDate)}';
    final firstDay = TripOverviewDayLabel.from(trip.startDate, stay.firstDate);
    final lastDay = TripOverviewDayLabel.from(trip.startDate, stay.lastDate);
    final daysLabel = firstDay == lastDay
      ? 'Day $firstDay' : 'Days $firstDay–$lastDay';
    final hotels = stay.checkIns;
    final stops = stay.placeCount;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('city-overview-${stay.index}'),
        onTap: () => onDaySelected(stay.firstDate),
        child: IntrinsicHeight(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 15, 15, 13),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _rail(isLast: isLast),
              const SizedBox(width: 13),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(title, maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _dark, fontSize: 15,
                        fontWeight: FontWeight.w800))),
                    const Icon(Icons.chevron_right_rounded,
                      color: _muted, size: 19),
                  ]),
                  const SizedBox(height: 3),
                  Row(children: [
                    Text(daysLabel,
                      style: const TextStyle(color: _muted, fontSize: 12)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('· $dateRange', maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12))),
                  ]),
                  if (stops != null) ...[
                    const SizedBox(height: 5),
                    Text('$stops ${stops == 1 ? 'planned place' : 'planned places'}',
                      style: const TextStyle(color: _muted, fontSize: 12)),
                  ],
                  if (hotels != null && hotels.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text('Check-in: ${hotels.map((hotel) => hotel.title).join(' · ')}',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12)),
                  ],
                ],
              )),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _transfer(BuildContext context, IntercityLeg leg) {
    final count = bookings?.where(leg.matches).length;
    final label = [
      'Day ${leg.arrivalDay} · ${MaterialLocalizations.of(context).formatMediumDate(leg.arrivalDate)}',
      if (count != null)
        count == 0 ? 'No transfer booked'
          : '$count ${count == 1 ? 'booking' : 'bookings'}',
    ].join(' · ');
    return Material(
      color: TripUiStyle.soft,
      child: InkWell(
        key: ValueKey('city-transfer-${leg.arrivalDay}'),
        onTap: () => onDaySelected(leg.arrivalDate),
        child: IntrinsicHeight(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 8, 15, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _rail(transfer: true),
              const SizedBox(width: 13),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(leg.label, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dark, fontSize: 12,
                      fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 11)),
                ],
              )),
              const Icon(Icons.chevron_right_rounded,
                color: _muted, size: 18),
            ]),
          ),
        ),
      ),
    );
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
