import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/trip_expense_payment_service.dart';
import 'package:waypoint/features/trips/services/trip_members_service.dart';

void main() {
  const members = [
    TripMember(id: 'me', name: 'Me', accountUid: 'me'),
    TripMember(id: 'friend', name: 'Friend', accountUid: 'friend'),
  ];
  Map<String, dynamic> expense(String payer, double amount, {String currency = 'EUR', bool settled = false}) => {
    'amount': amount, 'currency': currency, 'paidByMemberId': payer,
    'splitMemberIds': ['me', 'friend'],
    'settledMemberIds': settled ? ['me', 'friend'] : <String>[],
  };
  test('personal balances net only outstanding shares between the same people and currency', () {
    final result = personalExpenseBalances([
      expense('me', 50), expense('friend', 10),
      expense('me', 30, settled: true), expense('friend', 600, currency: 'MKD'),
    ], members, 'me');
    expect(result, {'friend': {'EUR': 20.0, 'MKD': -300.0}});
  });
  test('settled or exactly offset amounts do not appear', () {
    expect(personalExpenseBalances([expense('me', 20), expense('friend', 20)],
      members, 'me'), isEmpty);
    expect(personalExpenseBalances([expense('me', 20, settled: true)],
      members, 'me'), isEmpty);
  });
}
