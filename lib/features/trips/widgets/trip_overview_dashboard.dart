import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../models/trip_overview_snapshot.dart';
import '../models/trip_reservation.dart';
import 'trip_city_overview.dart';

/// Compact, read-only trip landing dashboard backed by existing streams.
class TripOverviewDashboard extends StatelessWidget {
  const TripOverviewDashboard({
    super.key,
    required this.trip,
    required this.onOpenDay,
    required this.onItinerary,
    required this.onExplore,
    required this.onMap,
    required this.onBudget,
    required this.onReservations,
    required this.onTripmates,
    this.now,
    this.activities,
    this.bookings,
    this.groupExpenses,
    this.canSeeGroupExpenses = false,
    this.activitiesError = false,
    this.bookingsError = false,
    this.expensesError = false,
  });

  final Trip trip;
  final DateTime? now;
  final List<ItineraryActivity>? activities;
  final List<TripReservation>? bookings;
  final List<Map<String, dynamic>>? groupExpenses;
  final bool canSeeGroupExpenses, activitiesError, bookingsError, expensesError;
  final ValueChanged<DateTime> onOpenDay;
  final VoidCallback onItinerary, onExplore, onMap, onBudget, onReservations, onTripmates;

  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _border = Color(0xFFE0EBEF);
  static const _pale = Color(0xFFE9F5F6);

  Widget _heading(String title, {String? action, VoidCallback? onAction}) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
    child: Row(children: [
      Expanded(child: Text(title, style: const TextStyle(
        color: _dark, fontSize: 16, fontWeight: FontWeight.w800))),
      if (action != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(foregroundColor: _teal,
            visualDensity: VisualDensity.compact),
          child: Text(action, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
        ),
    ]),
  );

  Widget _metric(IconData icon, String value, String label) => Expanded(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: _teal, size: 15),
        const SizedBox(width: 5),
        Flexible(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _dark, fontSize: 17, fontWeight: FontWeight.w900))),
      ]),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(color: _muted, fontSize: 10)),
    ]),
  );

  Widget _overviewCard(TripOverviewSnapshot summary) => Container(
    padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: _border),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 34, height: 34,
          decoration: BoxDecoration(color: _pale, borderRadius: BorderRadius.circular(11)),
          child: const Icon(Icons.travel_explore_rounded, color: _teal, size: 21)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('YOUR JOURNEY',
            style: TextStyle(color: _muted, fontSize: 10, fontWeight: FontWeight.w800,
              letterSpacing: 1.2)),
          const SizedBox(height: 2),
          Text(summary.status, style: const TextStyle(color: _dark,
            fontWeight: FontWeight.w900, fontSize: 16)),
        ])),
        const Icon(Icons.auto_awesome_rounded, color: _teal, size: 18),
      ]),
      const SizedBox(height: 12),
      const Divider(height: 1, color: _border),
      const SizedBox(height: 10),
      Row(children: [
        _metric(Icons.date_range_outlined, '${trip.durationInDays}', 'Days'),
        _metric(Icons.place_outlined,
          activitiesError ? '—' : activities == null ? '…' : '${summary.plannedStops}',
          'Planned places'),
        _metric(Icons.confirmation_number_outlined,
          bookings == null ? '…' : '${summary.reservationCount}', 'Reservations'),
      ]),
    ]),
  );

  Widget _reservationPreview(BuildContext context, TripOverviewSnapshot summary) {
    if (bookingsError) {
      return _notice('Could not load reservations. Open Reservations to try again.');
    }
    if (bookings == null) {
      return _notice('Loading reservations…');
    }
    final next = summary.nextReservation;
    if (next == null) {
      return _notice(bookings!.isEmpty
        ? 'No reservations saved yet.'
        : '${bookings!.length} saved · No upcoming reservations.');
    }
    final label = [
      MaterialLocalizations.of(context).formatMediumDate(next.date),
      if (next.startTime.isNotEmpty) next.startTime,
    ].join(' · ');
    return InkWell(
      key: const ValueKey('overview-next-reservation'),
      onTap: onReservations,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17),
          border: Border.all(color: _border)),
        child: Row(children: [
          Container(width: 40, height: 40,
            decoration: BoxDecoration(color: _pale, borderRadius: BorderRadius.circular(12)),
            child: Icon(next.type == ReservationType.flight ? Icons.flight_outlined :
              next.type == ReservationType.accommodation ? Icons.hotel_outlined :
              Icons.confirmation_number_outlined, color: _teal, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(next.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _dark, fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 4),
            Text('${next.type.label} · $label', maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 12)),
          ])),
          const Icon(Icons.chevron_right_rounded, color: _teal),
        ]),
      ),
    );
  }

  Widget _notice(String text) => Container(
    width: double.infinity, padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _border)),
    child: Text(text, style: const TextStyle(color: _muted, fontSize: 12)),
  );

  Widget _informationTile({
    required IconData icon, required String title, required String detail,
    required VoidCallback onTap,
  }) => Expanded(child: InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(16),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 22, color: _teal),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(color: _dark, fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(detail, maxLines: 3, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted, fontSize: 11)),
      ]),
    ),
  ));

  @override
  Widget build(BuildContext context) {
    final summary = TripOverviewSnapshot.build(
      trip: trip, now: now ?? DateTime.now(),
      activities: activities ?? const [], reservations: bookings ?? const [],
      groupExpenses: groupExpenses ?? const [],
    );
    final reservationsToReview = bookings == null ? 0 : bookings!
        .where((booking) => booking.outsideTripDates(trip.startDate, trip.endDate))
        .length;
    final currencyTotals = summary.groupSpending.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    final extraCurrencies = currencyTotals.length > 2
      ? ' · +${currencyTotals.length - 2} currencies' : '';
    final expenseDetail = !canSeeGroupExpenses ? 'Shared expenses are restricted'
      : expensesError ? 'Could not load expenses'
      : groupExpenses == null ? 'Loading group spending…'
      : currencyTotals.isEmpty ? 'Open your budget and expenses'
      : 'Group: ${currencyTotals.take(2).map((entry) =>
        '${entry.key} ${entry.value.toStringAsFixed(2)}').join(' · ')}$extraCurrencies';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _overviewCard(summary),
      if (trip.citySchedule != null && trip.citySchedule!.destinations.length > 1) ...[
        _heading('Your city route'),
        Text('${trip.citySchedule!.destinations.length} cities · ${trip.durationInDays} days',
          style: const TextStyle(color: _muted, fontSize: 12)),
        const SizedBox(height: 8),
        TripCityOverview(trip: trip, activities: activities, bookings: bookings,
          onDaySelected: onOpenDay),
      ],
      _heading('Reservations', action: 'View all', onAction: onReservations),
      if (reservationsToReview > 0) ...[
        InkWell(
          key: const ValueKey('overview-reservations-warning'),
          borderRadius: BorderRadius.circular(16),
          onTap: onReservations,
          child: Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6E9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1CF97)),
            ),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded,
                color: Color(0xFF9A5B12), size: 24),
              const SizedBox(width: 10),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$reservationsToReview ${reservationsToReview == 1 ? 'reservation needs' : 'reservations need'} review',
                    style: const TextStyle(
                      color: Color(0xFF86500F), fontSize: 13,
                      fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  const Text('Booking dates do not match the trip. '
                      'Original reservations were not changed.',
                    style: TextStyle(color: Color(0xFF86500F), fontSize: 11)),
                ],
              )),
              const Icon(Icons.chevron_right_rounded,
                color: Color(0xFF9A5B12), size: 21),
            ]),
          ),
        ),
      ],
      _reservationPreview(context, summary),
      _heading('Budget & travelers'),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _informationTile(icon: Icons.account_balance_wallet_outlined, title: 'Budget',
          detail: expenseDetail, onTap: onBudget),
        const SizedBox(width: 8),
        _informationTile(icon: Icons.people_outline_rounded, title: 'Tripmates',
          detail: '${trip.effectiveTravelers} travelers', onTap: onTripmates),
      ]),
    ]);
  }
}
