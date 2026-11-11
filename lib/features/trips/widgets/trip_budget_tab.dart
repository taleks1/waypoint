import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import 'trip_expense_sheet.dart';

class TripBudgetTab extends StatefulWidget {
  const TripBudgetTab({super.key, required this.trip});

  final Trip trip;

  @override
  State<TripBudgetTab> createState() => _TripBudgetTabState();
}

class _TripBudgetTabState extends State<TripBudgetTab> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);
  static const cream = Color(0xFFF8F5EC);

  String _currency = 'EUR';

  DocumentReference<Map<String, dynamic>> get _trip =>
      FirebaseFirestore.instance.collection('trips').doc(widget.trip.id);

  CollectionReference<Map<String, dynamic>> get _expenses =>
      _trip.collection('expenses');

  @override
  void initState() {
    super.initState();
    _loadPreferredCurrency();
  }

  Future<void> _loadPreferredCurrency() async {
    try {
      final document = await _trip.get();
      final value = document.data()?['budgetCurrency'] as String?;
      if (mounted && ['EUR', 'MKD', 'USD', 'GBP'].contains(value)) {
        setState(() => _currency = value!);
      }
    } catch (_) {}
  }

  Future<void> _changeCurrency(String currency) async {
    setState(() => _currency = currency);
    try {
      await _trip.update({'budgetCurrency': currency});
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save preferred currency.')),
      );
    }
  }

  double _getBudget(Map<String, dynamic> data) {
    final targets = data['budgetTargets'];
    if (targets is Map && targets[_currency] is num) {
      return (targets[_currency] as num).toDouble();
    }
    if (_currency == 'EUR') {
      return (data['budgetTargetEUR'] as num?)?.toDouble() ?? 0;
    }
    return 0;
  }

  Future<void> _editBudget(double current) async {
    final controller = TextEditingController(
      text: current > 0 ? current.toStringAsFixed(2) : '',
    );

    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Trip budget'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Planned amount (' + _currency + ')',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (value == null || value < 0 || !value.isFinite) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Enter a valid amount.')),
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (amount == null || !mounted) return;
    try {
      await _trip.update({
        'budgetTargets.' + _currency: amount,
        'budgetCurrency': _currency,
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save budget: $error')),
      );
    }
  }

  Future<void> _deleteExpense(
    QueryDocumentSnapshot<Map<String, dynamic>> expense,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text('Remove this expense from your trip?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await expense.reference.delete();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete expense: $error')),
      );
    }
  }

  Widget _metric(String title, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: darkTeal,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
        ],
      );

  Widget _expenseCard(QueryDocumentSnapshot<Map<String, dynamic>> expense) {
    final data = expense.data();
    final currency = tripExpenseCurrency(data);
    final amount = tripExpenseAmount(data);
    final count = (data['splitCount'] as num?)?.toInt() ?? 1;
    final category = data['category'] as String? ?? 'Other';
    final activity = data['activityTitle'] as String?;

    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: teal.withValues(alpha: 0.10),
            child: const Icon(Icons.receipt_outlined, color: teal),
          ),
          title: Text(
            data['title'] as String? ?? 'Expense',
            style: const TextStyle(
              color: darkTeal,
              fontWeight: FontWeight.w800,
            ),
          ),
          subtitle: Text(
            category +
                (activity == null || activity.isEmpty ? '' : ' · ' + activity) +
                (count > 1 ? ' · Split ' + count.toString() : ''),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 11),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatTripMoney(amount, currency),
                style: const TextStyle(
                  color: darkTeal,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Expense options',
                onSelected: (value) {
                  if (value == 'delete') _deleteExpense(expense);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete expense'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _trip.snapshots(),
      builder: (context, tripSnapshot) {
        if (tripSnapshot.hasError) {
          return const Center(child: Text('Could not load trip budget.'));
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _expenses.orderBy('createdAt', descending: true).snapshots(),
          builder: (context, expenseSnapshot) {
            if (expenseSnapshot.hasError) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Could not load expenses. Check Firestore permissions.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            if (!tripSnapshot.hasData || !expenseSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final budget = _getBudget(tripSnapshot.data!.data() ?? {});
            final expenses = expenseSnapshot.data!.docs;
            final selectedCurrencyExpenses = expenses.where(
              (expense) =>
                  tripExpenseCurrency(expense.data()) == _currency,
            ).toList();
            final spent = selectedCurrencyExpenses.fold<double>(
              0,
              (total, expense) =>
                  total + tripExpenseAmount(expense.data()),
            );

            final byCategory = <String, double>{};
            for (final expense in selectedCurrencyExpenses) {
              final data = expense.data();
              final category = data['category'] as String? ?? 'Other';
              byCategory.update(
                category,
                (existing) => existing + tripExpenseAmount(data),
                ifAbsent: () => tripExpenseAmount(data),
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(19, 20, 19, 36),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Trip budget',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: darkTeal,
                        ),
                      ),
                    ),
                    DropdownButton<String>(
                      value: _currency,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                        DropdownMenuItem(value: 'MKD', child: Text('MKD')),
                        DropdownMenuItem(value: 'USD', child: Text('USD')),
                        DropdownMenuItem(value: 'GBP', child: Text('GBP')),
                      ],
                      onChanged: (value) {
                        if (value != null) _changeCurrency(value);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                const Text(
                  'Track expenses and categories. Totals are grouped by currency.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 17),
                Container(
                  padding: const EdgeInsets.all(19),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE7ECE9)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Planned budget',
                          style: TextStyle(color: muted, fontSize: 12)),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formatTripMoney(budget, _currency),
                                style: const TextStyle(
                                  color: darkTeal,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 27,
                                ),
                              ),
                            ),
                          ),
                          IconButton.outlined(
                            tooltip: 'Edit budget',
                            onPressed: () => _editBudget(budget),
                            icon: const Icon(Icons.edit_outlined, color: teal),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: budget > 0
                            ? (spent / budget).clamp(0.0, 1.0)
                            : 0,
                        color: budget > 0 && spent > budget
                            ? Colors.deepOrange
                            : teal,
                        backgroundColor: const Color(0xFFE7EEEB),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: _metric(
                              'Spent',
                              formatTripMoney(spent, _currency),
                            ),
                          ),
                          Expanded(
                            child: _metric(
                              budget > 0 ? 'Remaining' : 'Set budget',
                              budget > 0
                                  ? formatTripMoney(budget - spent, _currency)
                                  : '—',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (byCategory.isNotEmpty) ...[
                  const SizedBox(height: 25),
                  const Text(
                    'Spending by category',
                    style: TextStyle(
                      color: darkTeal,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final entry in byCategory.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(
                                    color: darkTeal,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                formatTripMoney(entry.value, _currency),
                                style: const TextStyle(
                                  color: darkTeal,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: spent > 0
                                ? (entry.value / spent).clamp(0.0, 1.0)
                                : 0,
                            minHeight: 5,
                            color: teal,
                            backgroundColor: const Color(0xFFE7EEEB),
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 19),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Expenses',
                        style: TextStyle(
                          color: darkTeal,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => showTripExpenseSheet(
                        context,
                        trip: widget.trip,
                        preferredCurrency: _currency,
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add expense'),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                if (expenses.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(27),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(19),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.receipt_long_outlined,
                            color: teal, size: 38),
                        SizedBox(height: 13),
                        Text(
                          'No expenses yet',
                          style: TextStyle(
                            color: darkTeal,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Add your first cost from this page or an itinerary place.',
                          style: TextStyle(
                            color: muted,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  for (final expense in expenses) _expenseCard(expense),
                const SizedBox(height: 14),
                if (expenses.any(
                  (expense) =>
                      tripExpenseCurrency(expense.data()) != _currency,
                ))
                  const Text(
                    'Expenses in other currencies are shown below but are not '
                    'converted into the budget total.',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
