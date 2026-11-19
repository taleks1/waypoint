import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_expense_sheet.dart';

void main() {
  test('reservation total includes original cost and extra luggage exactly once', () {
    final expenses = <Map<String, dynamic>>[
      {'reservationId': 'flight', 'activityId': 'reservation_flight',
        'amount': 50, 'currency': 'EUR'},
      {'reservationId': 'flight', 'amount': 10, 'currency': 'EUR'},
      {'reservationId': 'other', 'amount': 100, 'currency': 'EUR'},
    ];
    expect(reservationExpenseTotals(expenses, 'flight'), {'EUR': 60.0});
    expenses[1]['amount'] = 15;
    expect(reservationExpenseTotals(expenses, 'flight'), {'EUR': 65.0});
    expenses.removeAt(1);
    expect(reservationExpenseTotals(expenses, 'flight'), {'EUR': 50.0});
  });

  test('legacy itinerary links count and currencies are not added together', () {
    final expenses = <Map<String, dynamic>>[
      {'activityId': 'reservation_stay', 'amountEUR': 50},
      {'reservationId': 'stay', 'amount': 600, 'currency': 'MKD'},
    ];
    expect(reservationExpenseTotals(expenses, 'stay'), {'EUR': 50.0, 'MKD': 600.0});
    expect(reservationExpenseTotals(expenses, 'missing'), isEmpty);
  });
}
