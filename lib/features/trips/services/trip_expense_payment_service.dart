import 'package:cloud_firestore/cloud_firestore.dart';

import 'trip_members_service.dart';

/// An expense records one original payer. A paid split means the member
/// has reimbursed that payer; the payer's own share is always settled.
class TripExpensePayment {
  const TripExpensePayment({
    required this.payerId,
    required this.shares,
    required this.paidIds,
    required this.currency,
  });

  final String payerId;
  final Map<String, double> shares;
  final Set<String> paidIds;
  final String currency;

  bool isPaid(String memberId) => memberId == payerId ||
      paidIds.contains(memberId) || (shares[memberId] ?? 0) <= 0;
  int get unpaidCount => shares.keys.where((id) => !isPaid(id)).length;
  double dueFor(String memberId) => isPaid(memberId) ? 0 : shares[memberId] ?? 0;
}

/// Resolve old account/manual aliases consistently, without silently dropping
/// unknown participants or reallocating their share.
TripExpensePayment? expensePayment(
  Map<String, dynamic> data,
  List<TripMember> members,
) {
  final payer = canonicalTripMemberId(members,
      data['paidByMemberId'] as String? ?? data['paidByUid'] as String?);
  final raw = data['splitMemberIds'];
  final amount = (data['amount'] as num? ?? data['amountEUR'] as num?)?.toDouble();
  if (payer == null || raw is! List || amount == null ||
      !amount.isFinite || amount <= 0) {
    return null;
  }
  final ids = raw.whereType<String>().toSet().toList();
  if (ids.isEmpty) return null;
  final shares = <String, double>{};
  // Allocate minor units so displayed amounts sum exactly to the expense.
  final cents = (amount * 100).round();
  final base = cents ~/ ids.length;
  final remainder = cents % ids.length;
  for (var index = 0; index < ids.length; index++) {
    final id = canonicalTripMemberId(members, ids[index]);
    if (id == null) return null;
    final share = (base + (index < remainder ? 1 : 0)) / 100.0;
    shares.update(id, (value) => value + share, ifAbsent: () => share);
  }
  final stored = data['settledMemberIds'];
  final paid = <String>{};
  if (stored is List) {
    for (final id in stored.whereType<String>()) {
      final canonical = canonicalTripMemberId(members, id);
      if (canonical != null && shares.containsKey(canonical)) paid.add(canonical);
    }
  }
  return TripExpensePayment(payerId: payer, shares: shares, paidIds: paid,
      currency: data['currency'] as String? ?? 'EUR');
}

Map<String, double> unpaidExpenseTotals(
  Iterable<Map<String, dynamic>> expenses,
  List<TripMember> members,
  String? uid,
) {
  final totals = <String, double>{};
  if (uid == null) return totals;
  TripMember? mine;
  for (final member in members) {
    if (member.isCurrentUser(uid)) {
      mine = member;
      break;
    }
  }
  if (mine == null) return totals;
  for (final data in expenses) {
    final payment = expensePayment(data, members);
    if (payment == null) continue;
    final due = payment.dueFor(mine.id);
    if (due <= 0) continue;
    totals.update(payment.currency, (total) => total + due, ifAbsent: () => due);
  }
  return totals;
}

/// Reimbursements survive ordinary edits; changing the original payer,
/// currency or allocated amounts requires reviewing payment statuses.
List<String> retainedSettlements(Map<String, dynamic> oldData,
    Map<String, dynamic> newData, List<TripMember> members) {
  final old = expensePayment(oldData, members);
  final next = expensePayment(newData, members);
  if (old == null || next == null || old.payerId != next.payerId ||
      old.currency != next.currency || old.shares.length != next.shares.length ||
      old.shares.entries.any((entry) => next.shares[entry.key] != entry.value)) {
    return [];
  }
  return old.paidIds.where(next.shares.containsKey).toList();
}

Future<void> setTripExpenseSettled(
  DocumentReference<Map<String, dynamic>> ref,
  List<TripMember> members,
  String memberId,
  bool paid,
) async {
  await FirebaseFirestore.instance.runTransaction((transaction) async {
    final snapshot = await transaction.get(ref);
    final data = snapshot.data();
    if (data == null) throw StateError('Expense unavailable.');
    final payment = expensePayment(data, members);
    if (payment == null || !payment.shares.containsKey(memberId) ||
        memberId == payment.payerId) {
      throw StateError('This payment is not available.');
    }
    final ids = {...payment.paidIds};
    if (paid) {
      ids.add(memberId);
    } else {
      ids.remove(memberId);
    }
    transaction.update(ref, {
      'settledMemberIds': ids.toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });
}
