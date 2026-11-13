import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/trip_expense_email_service.dart';
import 'package:waypoint/features/trips/services/trip_members_service.dart';

void main() {
  const roster = [
    TripMember(id: 'owner', name: 'Elena', accountUid: 'owner', isOwner: true),
    TripMember(id: 'ana', name: 'Ana Petrova', email: 'ana@example.com'),
    TripMember(id: 'friend', name: 'Marko', email: 'marko@example.com', accountUid: 'friend'),
    TripMember(id: 'other', name: 'Other', email: 'other@example.com'),
  ];
  final expense = <String, dynamic>{
    'title': 'Dinner in Paris', 'amount': 30.0, 'currency': 'EUR',
    'paidByMemberId': 'owner', 'splitMemberIds': ['owner', 'ana', 'friend'],
  };
  List<ExpenseUpdateEmail> drafts(Map<String, dynamic> data, {String sender = 'owner'}) =>
      buildExpenseUpdateEmails(expense: data, members: roster,
        tripTitle: 'Trip to Paris', senderUid: sender);

  test('only budget-only debtors get individual expense updates', () {
    final result = drafts(expense);
    expect(result, hasLength(1));
    final email = result.single;
    expect(email.email, 'ana@example.com');
    expect(email.body, contains('Hi Ana!'));
    expect(email.body, contains('Total amount: €30.00'));
    expect(email.body, contains('Split between: 3 people'));
    expect(email.body, contains('Your share: €10.00'));
    expect(email.body, contains('I covered the expense'));
    expect(email.mailto.scheme, 'mailto');
    expect(email.mailto.queryParameters['body'], email.body);
  });

  test('uses exact ledger allocation and names the real payer', () {
    final result = drafts({...expense, 'amount': 10.0,
      'paidByMemberId': 'friend'});
    expect(result.single.shareLabel, '€3.33');
    expect(result.single.body, contains('payable to Marko'));
    expect(result.single.body, isNot(contains('I covered')));
  });

  test('settled or excluded participants do not get an email', () {
    expect(drafts({...expense, 'settledMemberIds': ['ana']}), isEmpty);
    expect(drafts({...expense, 'splitMemberIds': ['owner', 'friend']}), isEmpty);
    expect(drafts({...expense, 'paidByMemberId': 'ana'}), isEmpty);
  });
}
