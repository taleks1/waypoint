import '../services/trip_expense_payment_service.dart';
import '../services/trip_members_service.dart';

/// A private target per trip and currency. Never stored on the shared trip.
class PersonalTripBudget {
  const PersonalTripBudget({this.currency, this.targets = const {}});
  final String? currency;
  final Map<String, double> targets;

  double target(String code) => targets[code] ?? 0;

  factory PersonalTripBudget.fromProfile(Map<String, dynamic>? profile, String tripId) {
    final all = profile?['personalTripBudgets'];
    final record = all is Map ? all[tripId] : null;
    return record is Map ? PersonalTripBudget.fromRecord(record) : const PersonalTripBudget();
  }

  factory PersonalTripBudget.fromRecord(Map? record) {
    if (record == null) return const PersonalTripBudget();
    final currency = record['currency'];
    final raw = record['targets'];
    final targets = <String, double>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final code = entry.key;
        final value = entry.value;
        if (code is String && RegExp(r'^[A-Z]{3}$').hasMatch(code) &&
            value is num && value.isFinite && value >= 0) {
          targets[code] = value.toDouble();
        }
      }
    }
    return PersonalTripBudget(
      currency: currency is String && RegExp(r'^[A-Z]{3}$').hasMatch(currency) ? currency : null,
      targets: Map.unmodifiable(targets),
    );
  }
}

class PersonalExpenseShare {
  const PersonalExpenseShare({required this.amount, required this.currency, required this.personal});
  final double amount;
  final String currency;
  final bool personal;
}

class PersonalBudgetEntry<T> {
  const PersonalBudgetEntry(this.item, this.share);
  final T item;
  final PersonalExpenseShare share;
}

class PersonalBudgetSpending<T> {
  const PersonalBudgetSpending(this.entries, this.unresolvedCount);
  final List<PersonalBudgetEntry<T>> entries;
  final int unresolvedCount;
}

/// Use the same allocation as payment settlement, not the amount originally
/// paid. Reimbursements do not change spending or create additional expenses.
PersonalBudgetSpending<T> personalBudgetSpending<T>(Iterable<T> items, {
  required Map<String, dynamic> Function(T) dataFor,
  required List<TripMember> members,
  required String? memberId,
}) {
  final entries = <PersonalBudgetEntry<T>>[];
  var unresolved = 0;
  for (final item in items) {
    final data = dataFor(item);
    final payment = expensePayment(data, members);
    if (payment == null) {
      // Legacy personal expenses may predate stored split IDs.
      final payer = canonicalTripMemberId(members,
        data['paidByMemberId'] as String? ?? data['paidByUid'] as String?);
      final amount = (data['amount'] as num? ?? data['amountEUR'] as num?)?.toDouble();
      if (data['splitMode'] == 'dont_split' && payer != null && amount != null &&
          amount.isFinite && amount > 0) {
        if (payer == memberId) {
          entries.add(PersonalBudgetEntry(item, PersonalExpenseShare(
            amount: amount, currency: data['currency'] as String? ?? 'EUR', personal: true)));
        }
      } else {
        unresolved++;
      }
      continue;
    }
    final share = payment.shares[memberId];
    if (share == null || share <= 0) continue;
    entries.add(PersonalBudgetEntry(item, PersonalExpenseShare(
      amount: share, currency: payment.currency,
      personal: payment.shares.length == 1 && payment.payerId == memberId,
    )));
  }
  return PersonalBudgetSpending(entries, unresolved);
}

/// Private purchases never participate in payment allocations or shared totals.
List<PersonalBudgetEntry<T>> privateBudgetEntries<T>(Iterable<T> items, {
  required Map<String, dynamic> Function(T) dataFor,
}) {
  final result = <PersonalBudgetEntry<T>>[];
  for (final item in items) {
    final data = dataFor(item);
    final amount = data['amount'];
    final currency = data['currency'];
    if (amount is! num || !amount.isFinite || amount <= 0 || currency is! String) continue;
    result.add(PersonalBudgetEntry(item, PersonalExpenseShare(
      amount: amount.toDouble(), currency: currency, personal: true)));
  }
  return result;
}

/// Keep the group view when the trip plans multiple travelers or has historical
/// budget participants. A truly solo trip needs only one budget screen.
bool usesSingleBudget({required int travelers, required int rosterSize}) =>
    travelers <= 1 && rosterSize <= 1;
