import 'package:cloud_firestore/cloud_firestore.dart';

/// Presentation-only grouping; expense documents and their allocations remain independent.
class BudgetExpenseGroup<T> {
  BudgetExpenseGroup({required this.reservationId, required this.items,
    required this.fallbackTitle, required this.category, required this.earliestDate,
    required this.latestDate});
  final String? reservationId;
  final List<T> items;
  final String fallbackTitle, category;
  final DateTime earliestDate, latestDate;
}

String? expenseReservationId(Map<String, dynamic> data) {
  final id = data['reservationId'];
  if (id is String && id.trim().isNotEmpty) return id;
  final activity = data['activityId'];
  const prefix = 'reservation_';
  if (activity is String && activity.startsWith(prefix) && activity.length > prefix.length) {
    return activity.substring(prefix.length);
  }
  return null;
}

List<BudgetExpenseGroup<T>> groupBudgetExpenses<T>(Iterable<T> items,
    {required Map<String, dynamic> Function(T) dataFor}) {
  final groups = <String, List<T>>{};
  final result = <BudgetExpenseGroup<T>>[];
  DateTime date(Map<String, dynamic> data) {
    final value = data['date'] ?? data['createdAt'];
    return value is Timestamp ? value.toDate() : DateTime.fromMillisecondsSinceEpoch(0);
  }
  BudgetExpenseGroup<T> build(String? id, List<T> rows) {
    final dates = rows.map((row) => date(dataFor(row))).toList()..sort();
    final oldest = rows.reduce((a, b) => date(dataFor(a)).isAfter(date(dataFor(b))) ? b : a);
    final first = dataFor(oldest);
    String? linkedTitle;
    for (final row in rows) {
      final value = dataFor(row)['activityTitle'];
      if (value is String && value.trim().isNotEmpty) {
        linkedTitle = value;
        break;
      }
    }
    return BudgetExpenseGroup<T>(reservationId: id, items: rows,
      fallbackTitle: linkedTitle ?? (first['title'] as String?) ?? 'Reservation expenses',
      category: first['category'] as String? ?? 'Other',
      earliestDate: dates.first, latestDate: dates.last);
  }
  for (final item in items) {
    final id = expenseReservationId(dataFor(item));
    if (id == null) {
      result.add(build(null, [item]));
    } else {
      groups.putIfAbsent(id, () => []).add(item);
    }
  }
  for (final entry in groups.entries) {
    result.add(build(entry.key, entry.value));
  }
  return result;
}
