import 'itinerary_activity.dart';
import 'trip.dart';
import 'trip_reservation.dart';

/// Read-only overview of an existing trip. Does not modify bookings or stops.
class TripOverviewSnapshot {
  const TripOverviewSnapshot({
    required this.status,
    required this.plannedStops,
    required this.reservationCount,
    required this.featuredDay,
    required this.featuredStops,
    required this.nextReservation,
    required this.groupSpending,
  });

  final String status;
  final int plannedStops;
  final int reservationCount;
  final DateTime featuredDay;
  final List<ItineraryActivity> featuredStops;
  final TripReservation? nextReservation;
  final Map<String, double> groupSpending;

  static DateTime day(DateTime date) => DateTime.utc(date.year, date.month, date.day);

  static String statusFor(Trip trip, DateTime now) {
    final today = day(now), start = day(trip.startDate), end = day(trip.endDate);
    if (today.isAfter(end)) return 'Trip completed';
    if (!today.isBefore(start)) {
      final current = today.difference(start).inDays + 1;
      return 'Day $current of ${trip.durationInDays}';
    }
    final days = start.difference(today).inDays;
    return days == 1 ? 'Starts tomorrow' : 'Starts in $days days';
  }

  static TripOverviewSnapshot build({
    required Trip trip,
    required DateTime now,
    required List<ItineraryActivity> activities,
    required List<TripReservation> reservations,
    Iterable<Map<String, dynamic>> groupExpenses = const [],
  }) {
    final today = day(now), start = day(trip.startDate), end = day(trip.endDate);
    final base = today.isBefore(start) ? start : today.isAfter(end) ? end : today;
    final validStops = activities.where((activity) =>
      !activity.archived && activity.reservationId == null &&
      !day(activity.date).isBefore(start) && !day(activity.date).isAfter(end)).toList();
    final futureDays = validStops.map((stop) => day(stop.date))
      .where((date) => !date.isBefore(base)).toList()..sort();
    final selected = futureDays.isNotEmpty ? futureDays.first : base;
    final stops = ItineraryActivity.orderForDay(validStops.where(
      (stop) => day(stop.date) == selected,
    ));
    final upcoming = reservations.where((booking) =>
      !day(booking.date).isBefore(today)).toList()
      ..sort((a, b) {
        final order = day(a.date).compareTo(day(b.date));
        if (order != 0) {
          return order;
        }
        return a.startTime.compareTo(b.startTime);
      });
    final totals = <String, double>{};
    for (final expense in groupExpenses) {
      final raw = expense['amount'] ?? expense['amountEUR'];
      final amount = raw is num ? raw.toDouble() : null;
      final rawCurrency = expense['currency'];
      final currency = rawCurrency is String && RegExp(r'^[A-Z]{3}$').hasMatch(rawCurrency)
          ? rawCurrency : 'EUR';
      if (amount == null || !amount.isFinite || amount <= 0) {
        continue;
      }
      totals.update(currency, (value) => value + amount, ifAbsent: () => amount);
    }
    return TripOverviewSnapshot(
      status: statusFor(trip, now),
      plannedStops: validStops.length,
      reservationCount: reservations.length,
      featuredDay: DateTime(selected.year, selected.month, selected.day),
      featuredStops: List.unmodifiable(stops),
      nextReservation: upcoming.isEmpty ? null : upcoming.first,
      groupSpending: Map.unmodifiable(totals),
    );
  }
}
