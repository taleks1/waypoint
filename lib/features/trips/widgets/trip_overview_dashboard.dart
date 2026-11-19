import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../models/trip_overview_snapshot.dart';
import '../models/trip_reservation.dart';
import 'trip_city_overview.dart';
import 'trip_ui_style.dart';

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

  static const _teal = TripUiStyle.accent;
  static const _dark = TripUiStyle.ink;
  static const _muted = TripUiStyle.muted;
  static const _border = TripUiStyle.border;

  Widget _heading(String title, {String? action, VoidCallback? onAction}) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 9),
    child: Row(children: [
      Expanded(child: Text(title, style: const TextStyle(
        color: _dark, fontSize: 16, fontWeight: FontWeight.w800))),
      if (action != null)
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor: _teal,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Text(action, style: const TextStyle(
            fontWeight: FontWeight.w700, fontSize: 12)),
        ),
    ]),
  );

  Widget _metric(String value, String label) => Expanded(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(value, textAlign: TextAlign.center, maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _dark, fontSize: 18,
          fontWeight: FontWeight.w800)),
      const SizedBox(height: 2),
      Text(label, textAlign: TextAlign.center,
        style: const TextStyle(color: _muted, fontSize: 11)),
    ]),
  );

  Widget _overviewCard(TripOverviewSnapshot summary) => Padding(
    padding: const EdgeInsets.only(top: 11),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          key: const ValueKey('trip-at-a-glance-card'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: TripUiStyle.card(radius: 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Trip at a glance',
                style: TextStyle(color: _dark, fontSize: 14,
                  fontWeight: FontWeight.w800))),
            const SizedBox(height: 12),
            Row(children: [
              _metric('${trip.durationInDays}', 'Days'),
              _metric(activitiesError ? '—' : activities == null ? '…'
                : '${summary.plannedStops}', 'Places'),
              _metric(bookings == null ? '…' : '${summary.reservationCount}',
                'Reservations'),
            ]),
          ]),
        ),
        Positioned(
          top: -11,
          right: 12,
          child: Container(
            key: const ValueKey('trip-status-badge'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: summary.status == 'Trip completed'
                ? TripUiStyle.soft : const Color(0xFFE8F4F5),
              border: Border.all(color: TripUiStyle.background, width: 2),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(summary.status, maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: summary.status == 'Trip completed' ? _muted : _teal,
                fontWeight: FontWeight.w700, fontSize: 11)),
          ),
        ),
      ],
    ),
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
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: TripUiStyle.card(),
        child: Row(children: [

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
    decoration: TripUiStyle.card(),
    child: Text(text, style: const TextStyle(color: _muted, fontSize: 12)),
  );

  Widget _overviewLink({
    required String title,
    required String detail,
    required VoidCallback onTap,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(
                color: _dark, fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 12)),
            ],
          )),
          const SizedBox(width: 10),
          const Icon(Icons.chevron_right_rounded,
            color: _muted, size: 20),
        ]),
      ),
    ),
  );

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
        _heading('City route'),
        TripCityOverview(trip: trip, activities: activities, bookings: bookings,
          onDaySelected: onOpenDay),
      ],
      _heading('Reservations', action: 'View all', onAction: onReservations),
      if (reservationsToReview > 0)
        InkWell(
          key: const ValueKey('overview-reservations-warning'),
          borderRadius: BorderRadius.circular(12),
          onTap: onReservations,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF6E9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF1CF97)),
            ),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded,
                color: Color(0xFF9A5B12), size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(
                '$reservationsToReview ${reservationsToReview == 1 ? 'reservation needs' : 'reservations need'} review',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF86500F),
                  fontSize: 12, fontWeight: FontWeight.w700),
              )),
              const Icon(Icons.chevron_right_rounded,
                color: Color(0xFF9A5B12), size: 18),
            ]),
          ),
        ),
      _reservationPreview(context, summary),
      _heading('Budget & travelers'),
      Container(
        decoration: TripUiStyle.card(),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          _overviewLink(title: 'Budget',
            detail: expenseDetail, onTap: onBudget),
          const Divider(height: 1, indent: 16, endIndent: 16,
            color: _border),
          _overviewLink(title: 'Tripmates',
            detail: '${trip.effectiveTravelers} travelers',
            onTap: onTripmates),
        ]),
      ),
    ]);
  }
}
