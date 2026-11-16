import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'trip_members_service.dart';

/// An expense records one original payer. A paid split means the member
/// has reimbursed that payer; the payer's own share is always settled.
class TripExpensePayment {
  const TripExpensePayment({
    required this.payerId,
    required this.shares,
    required this.paidIds,
    required this.currency,
    this.coveredPeople = const {},
    this.unassignedCount = 0,
    this.unassignedAmount = 0,
    this.reportedUids = const {},
  });

  final String payerId;
  final Map<String, double> shares;
  final Set<String> paidIds;
  final String currency;
  /// Named dependents/partners whose portions are paid by an existing member.
  final Map<String, List<String>> coveredPeople;
  /// People included in the divisor but not represented by a trip member.
  final int unassignedCount;
  /// Their share is deliberately not charged to any listed member.
  final double unassignedAmount;
  int get peopleCount => shares.length + unassignedCount + coveredPeople.values
      .fold<int>(0, (total, names) => total + names.length);
  final Set<String> reportedUids;

  bool isReported(TripMember member) => !isPaid(member.id) &&
      member.accountUid != null && reportedUids.contains(member.accountUid);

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
  final extraRaw = data['splitExtraPeople'];
  final covered = <String, List<String>>{};
  final resolved = <({String id, List<String> names})>[];
  for (final rawId in ids) {
    final id = canonicalTripMemberId(members, rawId);
    if (id == null) return null;
    final rawNames = extraRaw is Map ? extraRaw[rawId] : null;
    if (rawNames != null && rawNames is! List) return null;
    final names = rawNames is List
        ? rawNames.whereType<String>().map((name) => name.trim())
            .where((name) => name.isNotEmpty && name.length <= 60).toList()
        : <String>[];
    if (rawNames is List && names.length != rawNames.length) return null;
    resolved.add((id: id, names: names));
    if (names.isNotEmpty) covered.putIfAbsent(id, () => []).addAll(names);
  }
  // Historical expenses may have a named dependent whose share belongs
  // to an adult. New expenses instead only specify a total person count.
  final assignedCount = resolved.fold<int>(
    0, (total, person) => total + 1 + person.names.length);
  final storedCount = data['splitCount'];
  if (storedCount != null &&
      (storedCount is! int || storedCount < assignedCount || storedCount > 100)) {
    return null;
  }
  final peopleCount = storedCount is int ? storedCount : assignedCount;
  if (peopleCount < 1 || peopleCount > 100) return null;
  // Divide by the total headcount, not the number of app users. Allocate
  // one share to each listed participant and leave any extra shares unassigned.
  final cents = (amount * 100).round();
  final base = cents ~/ peopleCount;
  final remainder = cents % peopleCount;
  var personIndex = 0;
  var allocatedCents = 0;
  for (final person in resolved) {
    var memberCents = 0;
    for (var i = 0; i < 1 + person.names.length; i++) {
      memberCents += base + (personIndex < remainder ? 1 : 0);
      personIndex++;
    }
    allocatedCents += memberCents;
    shares.update(person.id, (value) => value + memberCents / 100,
      ifAbsent: () => memberCents / 100);
  }
  final unassignedCount = peopleCount - assignedCount;
  final unassignedAmount = (cents - allocatedCents) / 100;
  final stored = data['settledMemberIds'];
  final paid = <String>{};
  if (stored is List) {
    for (final id in stored.whereType<String>()) {
      final canonical = canonicalTripMemberId(members, id);
      if (canonical != null && shares.containsKey(canonical)) paid.add(canonical);
    }
  }
  return TripExpensePayment(payerId: payer, shares: shares, paidIds: paid,
      coveredPeople: covered,
      unassignedCount: unassignedCount,
      unassignedAmount: unassignedAmount,
      currency: data['currency'] as String? ?? 'EUR',
      reportedUids: (data['paymentReports'] as Map? ?? {}).entries
          .where((entry) => entry.value == true)
          .map((entry) => entry.key.toString()).toSet());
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

/// Net outstanding amounts between the current user and each tripmate.
/// Positive means the tripmate owes the user, negative means the user owes them.
/// Keep currencies separate because reimbursements use the original currency.
Map<String, Map<String, double>> personalExpenseBalances(
  Iterable<Map<String, dynamic>> expenses, List<TripMember> members, String? uid,
) {
  final totals = <String, Map<String, double>>{};
  TripMember? current;
  for (final member in members) {
    if (member.isCurrentUser(uid)) {
      current = member;
      break;
    }
  }
  if (current == null) return totals;
  final mine = current.id;
  void add(String memberId, String currency, double amount) {
    final currencies = totals.putIfAbsent(memberId, () => {});
    currencies.update(currency, (value) => value + amount, ifAbsent: () => amount);
  }
  for (final data in expenses) {
    final payment = expensePayment(data, members);
    if (payment == null) continue;
    if (payment.payerId == mine) {
      for (final share in payment.shares.entries) {
        if (!payment.isPaid(share.key)) {
          add(share.key, payment.currency, share.value);
        }
      }
    } else {
      final due = payment.dueFor(mine);
      if (due > 0) add(payment.payerId, payment.currency, -due);
    }
  }
  for (final currencies in totals.values) {
    currencies.removeWhere((_, value) => value.abs() < 0.005);
  }
  totals.removeWhere((_, currencies) => currencies.isEmpty);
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

bool sameExpenseAllocation(Map<String, dynamic> oldData,
    Map<String, dynamic> newData, List<TripMember> members) {
  final old = expensePayment(oldData, members);
  final next = expensePayment(newData, members);
  return old != null && next != null && old.payerId == next.payerId &&
      old.currency == next.currency && old.shares.length == next.shares.length &&
      old.shares.entries.every((entry) => next.shares[entry.key] == entry.value);
}

bool needsPaymentAttention(Map<String, dynamic> data, List<TripMember> members,
    String? uid, {bool canConfirm = false}) {
  final payment = expensePayment(data, members);
  if (payment == null || uid == null) return false;
  return members.any((member) =>
      (member.isCurrentUser(uid) && payment.dueFor(member.id) > 0) ||
      ((canConfirm || members.any((payer) => payer.id == payment.payerId &&
          payer.isCurrentUser(uid))) && payment.isReported(member)));
}

Future<void> reportTripExpensePayment(
  DocumentReference<Map<String, dynamic>> ref,
  List<TripMember> members,
  bool reported,
) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return;
  await FirebaseFirestore.instance.runTransaction((transaction) async {
    final data = (await transaction.get(ref)).data();
    if (data == null) throw StateError('Expense unavailable.');
    final payment = expensePayment(data, members);
    final mine = members.where((member) => member.isCurrentUser(uid)).toList();
    if (payment == null || mine.isEmpty || payment.dueFor(mine.first.id) <= 0) {
      throw StateError('No outstanding payment.');
    }
    transaction.update(ref, {
      FieldPath(['paymentReports', uid]): reported ? true : FieldValue.delete(),
    });
  });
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
    final rawIds = (data['splitMemberIds'] as List).whereType<String>();
    final member = members.firstWhere((member) => member.id == memberId);
    transaction.update(ref, {
      'settledMemberIds': rawIds.where((id) =>
          ids.contains(canonicalTripMemberId(members, id))).toList(),
      if (member.accountUid != null)
        FieldPath(['paymentReports', member.accountUid!]): FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });
}
