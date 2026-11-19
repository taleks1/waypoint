import 'package:cloud_firestore/cloud_firestore.dart';

import 'budget_expense_group.dart';
import 'itinerary_activity.dart';
import 'trip_city_schedule.dart';
import 'trip_reservation.dart';

class BudgetCityRow {
  BudgetCityRow(this.key, this.label, {this.dayCount});
  final String key, label;
  final int? dayCount;
  double amount = 0;
  int expenseCount = 0;
  int missingRates = 0;
}

/// Reporting only: each expense is assigned exactly once, without changing
/// existing expense documents or payment allocations.
class BudgetCitySpending {
  BudgetCitySpending._(this.schedule, this.start, this.reservations, this.activities, this.rows);

  static const transferKey = 'transfer';
  static const unassignedKey = 'unassigned';
  final TripCitySchedule schedule;
  final DateTime start;
  final Map<String, TripReservation> reservations;
  final Map<String, ItineraryActivity> activities;
  final List<BudgetCityRow> rows;

  String bucketFor(Map<String, dynamic> data) {
    final reservationId = expenseReservationId(data);
    final booking = reservations[reservationId];
    if (booking != null && booking.intercity && booking.type.isTransport) {
      return transferKey;
    }
    final activity = activities[data['activityId']];
    // A deleted or archived stop must not be reassigned using its old plan.
    final recorded = data['date'];
    final date = booking?.date ?? (activity != null && !activity.archived ? activity.date : null)
        ?? (recorded is Timestamp ? recorded.toDate() : null);
    if (date == null) return unassignedKey;
    final index = schedule.cityIndexForDay(TripCitySchedule.dayNumber(start, date));
    return index == null ? unassignedKey : TripCitySchedule.key(schedule.destinations[index]);
  }

  static BudgetCitySpending calculate({
    required TripCitySchedule schedule, required DateTime start,
    required Iterable<Map<String, dynamic>> expenses,
    required Map<String, TripReservation> reservations,
    required Map<String, ItineraryActivity> activities,
    required double? Function(Map<String, dynamic>) convert,
  }) {
    final rows = [
      for (var i = 0; i < schedule.destinations.length; i++)
        BudgetCityRow(TripCitySchedule.key(schedule.destinations[i]), schedule.destinations[i].displayName,
          dayCount: schedule.days[i]),
      BudgetCityRow(transferKey, 'Intercity transport'),
      BudgetCityRow(unassignedKey, 'Other / outside trip dates'),
    ];
    final result = BudgetCitySpending._(schedule, start, reservations, activities, rows);
    final byKey = {for (final row in rows) row.key: row};
    for (final expense in expenses) {
      final row = byKey[result.bucketFor(expense)]!;
      row.expenseCount++;
      final amount = convert(expense);
      if (amount == null || !amount.isFinite) {
        row.missingRates++;
      } else {
        row.amount += amount;
      }
    }
    rows.removeWhere((row) => row.dayCount == null && row.expenseCount == 0);
    return result;
  }
}
