import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/trip_members_service.dart';
import 'package:waypoint/features/trips/services/trip_expense_payment_service.dart';

void main() {
  const members = [
    TripMember(id: 'owner', name: 'Owner', isOwner: true, accountUid: 'owner'),
    TripMember(id: 'friend', name: 'Friend', accountUid: 'friend'),
    TripMember(id: 'manual', name: 'Other', accountUid: 'other', aliases: {'other'}),
  ];
  final expense = <String, dynamic>{
    'amount': 90.0, 'currency': 'EUR', 'paidByMemberId': 'owner',
    'splitMemberIds': ['owner', 'friend', 'other'],
  };

  test('payer share is paid and other shares are due by default', () {
    final payment = expensePayment(expense, members)!;
    expect(payment.isPaid('owner'), isTrue);
    expect(payment.unpaidCount, 2);
    expect(payment.dueFor('friend'), 30.0);
    expect(unpaidExpenseTotals([expense], members, 'other'), {'EUR': 30.0});
    expect(unpaidExpenseTotals([expense], members, 'owner'), isEmpty);
  });

  test('settlement removes only that member reminder and aliases work', () {
    final settled = {...expense, 'settledMemberIds': ['other']};
    expect(unpaidExpenseTotals([settled], members, 'other'), isEmpty);
    expect(unpaidExpenseTotals([settled], members, 'friend'), {'EUR': 30.0});
    expect(expensePayment(settled, members)!.unpaidCount, 1);
  });

  test('shares sum to the original amount after rounding', () {
    final payment = expensePayment({...expense, 'amount': 10.0}, members)!;
    expect(payment.shares.values.fold<double>(0, (a, b) => a + b), closeTo(10, 0.0001));
    expect(payment.shares['owner'], 3.34);
  });

  test('ordinary edits retain settlements, changing amount resets them', () {
    final old = {...expense, 'settledMemberIds': ['friend']};
    expect(retainedSettlements(old, {...expense, 'title': 'Dinner'}, members), ['friend']);
    expect(retainedSettlements(old, {...expense, 'amount': 120.0}, members), isEmpty);
  });

  test('reported payment remains outstanding until confirmed', () {
    final reported = {...expense, 'paymentReports': {'friend': true}};
    final payment = expensePayment(reported, members)!;
    expect(payment.isReported(members[1]), isTrue);
    expect(payment.dueFor('friend'), 30.0);
    expect(needsPaymentAttention(reported, members, 'owner'), isTrue);
    expect(needsPaymentAttention(reported, members, 'friend'), isTrue);
    final settled = {...reported, 'settledMemberIds': ['friend']};
    expect(expensePayment(settled, members)!.isReported(members[1]), isFalse);
    expect(needsPaymentAttention(settled, members, 'friend'), isFalse);
    expect(needsPaymentAttention(settled, members, 'owner'), isFalse);
  });

  test('dependent and partner shares are collected under their responsible member', () {
    final withChild = <String, dynamic>{
      'amount': 40.0, 'currency': 'EUR', 'paidByMemberId': 'owner',
      'splitMemberIds': ['owner', 'friend', 'manual'],
      'splitExtraPeople': {'friend': ['Child']},
    };
    final payment = expensePayment(withChild, members)!;
    expect(payment.peopleCount, 4);
    expect(payment.coveredPeople['friend'], ['Child']);
    expect(payment.shares, {'owner': 10.0, 'friend': 20.0, 'manual': 10.0});
    expect(payment.dueFor('friend'), 20.0);
    expect(unpaidExpenseTotals([withChild], members, 'friend'), {'EUR': 20.0});
    expect(personalExpenseBalances([withChild], members, 'owner')['friend'], {'EUR': 20.0});
    expect(payment.shares.values.reduce((a, b) => a + b), 40);
    final settled = {...withChild, 'settledMemberIds': ['friend']};
    expect(expensePayment(settled, members)!.dueFor('friend'), 0);
    expect(retainedSettlements(settled, {...withChild, 'title': 'Train'}, members),
      ['friend']);
    expect(retainedSettlements(settled, {...withChild, 'splitExtraPeople': {}}, members),
      isEmpty);
  });

  test('weighted split handles cents and old records still split equally', () {
    final weighted = {...expense, 'amount': 10.0,
      'splitExtraPeople': {'friend': ['Partner']}};
    final payment = expensePayment(weighted, members)!;
    expect(payment.peopleCount, 4);
    expect(payment.shares.values.reduce((a, b) => a + b), closeTo(10, 0.0001));
    expect(payment.shares['owner'], 2.5);
    expect(payment.shares['friend'], 5);
    expect(payment.shares['manual'], 2.5);
    expect(expensePayment({...expense, 'amount': 10.0}, members)!.peopleCount, 3);
  });

  test('unknown legacy allocation is not silently redistributed', () {
    expect(expensePayment({...expense, 'splitMemberIds': ['owner', 'missing']}, members), isNull);
  });
}
