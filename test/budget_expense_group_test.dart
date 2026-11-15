import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/budget_expense_group.dart';

void main() {
  test('groups explicit and legacy reservation expenses, never merges ordinary costs', () {
    final rows = <Map<String, dynamic>>[
      {'reservationId': 'f', 'activityId': 'reservation_f', 'title': 'Flight',
        'amount': 50, 'date': Timestamp.fromDate(DateTime(2026, 12, 4))},
      {'activityId': 'reservation_f', 'title': 'Luggage', 'amount': 10,
        'date': Timestamp.fromDate(DateTime(2026, 12, 5))},
      {'title': 'Coffee', 'amount': 5},
      {'title': 'Coffee', 'amount': 6},
      {'reservationId': 'hotel', 'title': 'Stay', 'amount': 200},
    ];
    final groups = groupBudgetExpenses(rows, dataFor: (row) => row);
    expect(groups.length, 4);
    final flight = groups.singleWhere((group) => group.reservationId == 'f');
    expect(flight.items.length, 2);
    expect(flight.fallbackTitle, 'Flight');
    expect(flight.earliestDate, DateTime(2026, 12, 4));
    expect(flight.latestDate, DateTime(2026, 12, 5));
    expect(groups.expand((group) => group.items).length, rows.length);
    expect(groups.where((group) => group.reservationId == null).length, 2);
  });

  test('explicit reservation link wins and empty links remain standalone', () {
    expect(expenseReservationId({'reservationId': 'a', 'activityId': 'reservation_b'}), 'a');
    expect(expenseReservationId({'reservationId': '', 'activityId': 'reservation_'}), isNull);
  });
}
