import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/personal_trip_budget.dart';
import 'package:waypoint/features/trips/services/trip_members_service.dart';

void main() {
  test('single budget only for genuinely solo trips', () {
    expect(usesSingleBudget(travelers: 1, rosterSize: 1), isTrue);
    expect(usesSingleBudget(travelers: 3, rosterSize: 1), isFalse);
    expect(usesSingleBudget(travelers: 1, rosterSize: 2), isFalse);
  });

  const members = [
    TripMember(id: 'me', name: 'Me', accountUid: 'me'),
    TripMember(id: 'a', name: 'A', accountUid: 'a'),
    TripMember(id: 'b', name: 'B', accountUid: 'b'),
  ];
  Map<String, dynamic> expense(double amount, String payer, List<String> ids,
      {String mode = 'everyone', String currency = 'EUR', List<String> paid = const []}) => {
    'amount': amount, 'currency': currency, 'paidByMemberId': payer,
    'splitMode': mode, 'splitMemberIds': ids, 'settledMemberIds': paid,
  };

  test('personal budget includes own tickets and actual share rather than full payer amount', () {
    final rows = [
      expense(18, 'me', ['me'], mode: 'dont_split'),
      expense(18, 'a', ['a'], mode: 'dont_split'),
      expense(18, 'b', ['b'], mode: 'dont_split'),
      expense(300, 'me', ['me', 'a', 'b']),
      expense(60, 'a', ['me', 'a', 'b'], paid: ['me']),
    ];
    final result = personalBudgetSpending(rows, dataFor: (item) => item, members: members, memberId: 'me');
    expect(result.entries.map((entry) => entry.share.amount), [18, 100, 20]);
    expect(result.entries.map((entry) => entry.share.personal), [true, false, false]);
    expect(result.unresolvedCount, 0);
  });

  test('excludes other members and preserves cent rounding and currency', () {
    final rows = [
      expense(10, 'a', ['a', 'me', 'b'], currency: 'USD'),
      expense(25, 'me', ['a', 'b']),
      expense(12, 'b', ['b'], mode: 'dont_split'),
    ];
    final result = personalBudgetSpending(rows, dataFor: (item) => item, members: members, memberId: 'me');
    expect(result.entries.single.share.amount, 3.33);
    expect(result.entries.single.share.currency, 'USD');
  });

  test('Everyone total headcount leaves unlisted shares out of personal budgets', () {
    final shared = <String, dynamic>{
      'amount': 40.0,
      'currency': 'EUR',
      'paidByMemberId': 'me',
      'splitMode': 'everyone',
      'splitMemberIds': ['me', 'a'],
      'splitCount': 4,
    };
    final mine = personalBudgetSpending([shared],
        dataFor: (entry) => entry, members: members, memberId: 'me');
    final another = personalBudgetSpending([shared],
        dataFor: (entry) => entry, members: members, memberId: 'a');
    expect(mine.entries.single.share.amount, 10);
    expect(another.entries.single.share.amount, 10);
    expect(mine.unresolvedCount, 0);
    expect(another.unresolvedCount, 0);
  });

  test('dependent counted in responsible adult personal budget', () {
    final withChild = {
      'amount': 40.0, 'currency': 'EUR', 'paidByMemberId': 'me',
      'splitMemberIds': ['me', 'a', 'b'],
      'splitExtraPeople': {'a': ['Child']},
    };
    final result = personalBudgetSpending([withChild],
      dataFor: (item) => item, members: members, memberId: 'a');
    expect(result.entries.single.share.amount, 20.0);
    expect(result.unresolvedCount, 0);
  });

  test('legacy personal expense is allocated only to its payer; unknown splits are flagged', () {
    final rows = <Map<String, dynamic>>[
      {'amountEUR': 18, 'paidByUid': 'me', 'splitMode': 'dont_split'},
      {'amount': 10, 'paidByMemberId': 'a', 'splitMemberIds': ['unknown']},
    ];
    final result = personalBudgetSpending(rows, dataFor: (item) => item, members: members, memberId: 'me');
    expect(result.entries.single.share.amount, 18);
    expect(result.unresolvedCount, 1);
  });

  test('private purchases are separate from group allocations', () {
    final private = privateBudgetEntries([
      {'amount': 18, 'currency': 'EUR'},
      {'amount': 50, 'currency': 'EUR'},
    ], dataFor: (item) => item);
    final group = personalBudgetSpending([
      expense(300, 'a', ['me', 'a', 'b']),
    ], dataFor: (item) => item, members: members, memberId: 'me');
    expect(private.map((entry) => entry.share.amount), [18, 50]);
    expect(group.entries.single.share.amount, 100);
    expect(private.every((entry) => entry.share.personal), isTrue);
  });

  test('reads only the requested trip target and currency', () {
    final profile = <String, dynamic>{'personalTripBudgets': {
      'trip': {'currency': 'EUR', 'targets': {'EUR': 500, 'USD': 600, 'MKD': -1}},
      'other': {'currency': 'EUR', 'targets': {'EUR': 100}},
    }};
    final budget = PersonalTripBudget.fromProfile(profile, 'trip');
    expect(budget.currency, 'EUR');
    expect(budget.target('EUR'), 500);
    expect(budget.target('USD'), 600);
    expect(budget.target('MKD'), 0);
    expect(PersonalTripBudget.fromProfile(profile, 'missing').target('EUR'), 0);
    expect(PersonalTripBudget.fromProfile(profile, 'other').target('EUR'), 100);
  });
}
