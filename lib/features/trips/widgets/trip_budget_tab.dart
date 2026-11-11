import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';

class TripBudgetTab extends StatelessWidget {
  const TripBudgetTab({super.key, required this.trip});

  final Trip trip;

  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);
  static const cream = Color(0xFFF8F5EC);

  DocumentReference<Map<String, dynamic>> get _tripDocument =>
      FirebaseFirestore.instance.collection('trips').doc(trip.id);

  CollectionReference<Map<String, dynamic>> get _expenses =>
      _tripDocument.collection('expenses');

  Future<void> _editBudget(BuildContext context, double current) async {
    final controller = TextEditingController(
      text: current > 0 ? current.toStringAsFixed(2) : '',
    );

    final value = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Trip budget'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Total planned budget (EUR)',
            prefixText: '€ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final amount =
                  double.tryParse(controller.text.trim().replaceAll(',', '.'));
              if (amount == null || amount < 0 || !amount.isFinite) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('Enter a valid amount.')),
                );
                return;
              }
              Navigator.pop(dialogContext, amount);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (value == null || !context.mounted) return;
    try {
      await _tripDocument.update({'budgetTargetEUR': value});
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save budget: $error')),
      );
    }
  }

  Future<void> _addExpense(BuildContext context) async {
    final titleController = TextEditingController();
    final amountController = TextEditingController();
    String category = 'Food';

    final result = await showDialog<({String title, double amount, String category})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Add expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'What was it for?'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount (EUR)',
                    prefixText: '€ ',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'Food', child: Text('Food')),
                    DropdownMenuItem(
                      value: 'Transport',
                      child: Text('Transport'),
                    ),
                    DropdownMenuItem(value: 'Stay', child: Text('Stay')),
                    DropdownMenuItem(
                      value: 'Activities',
                      child: Text('Activities'),
                    ),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => category = value);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                final amount = double.tryParse(
                  amountController.text.trim().replaceAll(',', '.'),
                );
                if (title.isEmpty ||
                    amount == null ||
                    amount <= 0 ||
                    !amount.isFinite) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a description and valid amount.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  (title: title, amount: amount, category: category),
                );
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );

    titleController.dispose();
    amountController.dispose();

    if (result == null || !context.mounted) return;

    try {
      await _expenses.add({
        'title': result.title,
        'amountEUR': result.amount,
        'category': result.category,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save expense: $error')),
      );
    }
  }

  Future<void> _deleteExpense(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> expense,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text('This expense will be removed from the budget.'),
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

    if (confirmed != true || !context.mounted) return;

    try {
      await expense.reference.delete();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete expense: $error')),
      );
    }
  }

  String _money(num amount) => '€${amount.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _tripDocument.snapshots(),
      builder: (context, tripSnapshot) {
        if (tripSnapshot.hasError) {
          return const Center(child: Text('Could not load trip budget.'));
        }

        final budget =
            (tripSnapshot.data?.data()?['budgetTargetEUR'] as num?)
                    ?.toDouble() ??
                0;

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _expenses.orderBy('createdAt', descending: true).snapshots(),
          builder: (context, expensesSnapshot) {
            if (expensesSnapshot.hasError) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(25),
                  child: Text(
                    'Could not load expenses. Check Firestore access rules.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            if (!expensesSnapshot.hasData || !tripSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final expenses = expensesSnapshot.data!.docs;
            final spent = expenses.fold<double>(
              0,
              (total, item) =>
                  total + ((item.data()['amountEUR'] as num?)?.toDouble() ?? 0),
            );

            return ListView(
              padding: const EdgeInsets.fromLTRB(19, 22, 19, 35),
              children: [
                const Text(
                  'Trip budget',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: darkTeal,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Track expenses for this trip. Amounts are in EUR.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 18),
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
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _money(budget),
                              style: const TextStyle(
                                color: darkTeal,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton.outlined(
                            tooltip: 'Edit budget',
                            onPressed: () => _editBudget(context, budget),
                            icon: const Icon(Icons.edit_outlined, color: teal),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      LinearProgressIndicator(
                        value: budget > 0
                            ? (spent / budget).clamp(0.0, 1.0)
                            : 0,
                        backgroundColor: const Color(0xFFE8EFEC),
                        color: spent > budget && budget > 0
                            ? Colors.deepOrange
                            : teal,
                        minHeight: 7,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: _budgetMetric('Spent', _money(spent)),
                          ),
                          Expanded(
                            child: _budgetMetric(
                              budget > 0 ? 'Remaining' : 'Set a budget',
                              budget > 0 ? _money(budget - spent) : '—',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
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
                      onPressed: () => _addExpense(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add expense'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (expenses.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Column(
                      children: [
                        Icon(Icons.receipt_long_outlined,
                            color: teal, size: 38),
                        SizedBox(height: 12),
                        Text(
                          'No expenses yet',
                          style: TextStyle(
                            color: darkTeal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Add your first expense to track the total.',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                else
                  for (final expense in expenses)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: teal.withValues(alpha: 0.10),
                          child: const Icon(
                            Icons.receipt_outlined,
                            color: teal,
                          ),
                        ),
                        title: Text(
                          expense.data()['title'] as String? ?? 'Expense',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: darkTeal,
                          ),
                        ),
                        subtitle: Text(
                          expense.data()['category'] as String? ?? 'Other',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _money(
                                (expense.data()['amountEUR'] as num?) ?? 0,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: darkTeal,
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Expense options',
                              onSelected: (value) {
                                if (value == 'delete') {
                                  _deleteExpense(context, expense);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _budgetMetric(String title, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: darkTeal,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ],
      );
}
