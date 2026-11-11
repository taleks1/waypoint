import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';

double tripExpenseAmount(Map<String, dynamic> data) =>
    (data['amount'] as num?)?.toDouble() ??
    (data['amountEUR'] as num?)?.toDouble() ??
    0;

String tripExpenseCurrency(Map<String, dynamic> data) =>
    data['currency'] as String? ?? 'EUR';

String formatTripMoney(num amount, String currency) {
  final prefix = switch (currency) {
    'MKD' => 'MKD ',
    'EUR' => '€',
    'USD' => 'USD ',
    'GBP' => '£',
    _ => currency + ' ',
  };
  return prefix + amount.toStringAsFixed(2);
}

Future<bool> showTripExpenseSheet(
  BuildContext context, {
  required Trip trip,
  ItineraryActivity? activity,
  String? preferredCurrency,
}) async {
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (_) => TripExpenseSheet(
          trip: trip,
          activity: activity,
          preferredCurrency: preferredCurrency,
        ),
      ) ??
      false;
}

class TripExpenseSheet extends StatefulWidget {
  const TripExpenseSheet({
    super.key,
    required this.trip,
    this.activity,
    this.preferredCurrency,
  });

  final Trip trip;
  final ItineraryActivity? activity;
  final String? preferredCurrency;

  @override
  State<TripExpenseSheet> createState() => _TripExpenseSheetState();
}

class _TripExpenseSheetState extends State<TripExpenseSheet> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);

  final _amount = TextEditingController();
  final _title = TextEditingController();
  final _note = TextEditingController();

  static const categories = <String, IconData>{
    'Sightseeing': Icons.account_balance_rounded,
    'Food': Icons.restaurant_rounded,
    'Transport': Icons.directions_car_rounded,
    'Stay': Icons.hotel_rounded,
    'Shopping': Icons.shopping_bag_rounded,
    'Activities': Icons.local_activity_rounded,
    'Other': Icons.receipt_long_rounded,
  };

  String _currency = 'EUR';
  String _category = 'Sightseeing';
  String _splitMode = 'dont_split';
  late int _splitCount;
  late DateTime _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title.text = widget.activity?.title ?? '';
    _date = DateUtils.dateOnly(widget.activity?.date ?? widget.trip.startDate);
    _splitCount = widget.trip.travelers.clamp(1, 20);
    final value = widget.activity?.category?.toLowerCase() ?? '';
    if (value.contains('restaurant') ||
        value.contains('cafe') ||
        value.contains('bar')) {
      _category = 'Food';
    } else if (value.contains('hotel')) {
      _category = 'Stay';
    }
    _currency = widget.preferredCurrency ?? 'EUR';
    if (widget.preferredCurrency == null) _loadDefaultCurrency();
  }

  Future<void> _loadDefaultCurrency() async {
    try {
      final document = await FirebaseFirestore.instance
          .collection('trips')
          .doc(widget.trip.id)
          .get();
      final currency = document.data()?['budgetCurrency'] as String?;
      if (!mounted || currency == null) return;
      if (['EUR', 'MKD', 'USD', 'GBP'].contains(currency)) {
        setState(() => _currency = currency);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateUtils.dateOnly(widget.trip.startDate),
      lastDate: DateUtils.dateOnly(widget.trip.endDate),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = double.tryParse(
      _amount.text.trim().replaceAll(',', '.'),
    );
    final title = _title.text.trim();

    if (amount == null ||
        amount <= 0 ||
        !amount.isFinite ||
        title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a name and a valid amount.')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('trips')
          .doc(widget.trip.id)
          .collection('expenses')
          .add({
        'title': title,
        'amount': amount,
        'currency': _currency,
        'category': _category,
        'note': _note.text.trim(),
        'paidByUid': user.uid,
        'paidByName': user.displayName ?? user.email ?? 'You',
        'splitMode': _splitMode,
        'splitCount': _splitMode == 'dont_split'
            ? 1
            : _splitMode == 'everyone'
                ? widget.trip.travelers
                : _splitCount,
        'date': Timestamp.fromDate(_date),
        'activityId': widget.activity?.id,
        'activityTitle': widget.activity?.title,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save expense: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _splitMode == 'dont_split'
        ? 1
        : _splitMode == 'everyone'
            ? widget.trip.travelers
            : _splitCount;
    final parsedAmount = double.tryParse(
      _amount.text.trim().replaceAll(',', '.'),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 7, 15, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Add expense',
                      style: TextStyle(
                        color: darkTeal,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 23, 22, 25),
                children: [
                  const Text('Amount', style: TextStyle(color: muted)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 105,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(_currency),
                          initialValue: _currency,
                          items: const [
                            DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                            DropdownMenuItem(value: 'MKD', child: Text('MKD')),
                            DropdownMenuItem(value: 'USD', child: Text('USD')),
                            DropdownMenuItem(value: 'GBP', child: Text('GBP')),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _currency = value);
                            }
                          },
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _amount,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          keyboardType:
                              const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            hintText: '0.00',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Description',
                      style: TextStyle(color: muted)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _title,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'What was this expense for?',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Category', style: TextStyle(color: muted)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    items: [
                      for (final entry in categories.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(entry.value, size: 18, color: teal),
                              const SizedBox(width: 9),
                              Text(entry.key),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _category = value);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Notes', style: TextStyle(color: muted)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _note,
                    maxLines: 3,
                    minLines: 1,
                    decoration: const InputDecoration(
                      hintText: 'Add notes or a link',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline_rounded,
                        color: teal),
                    title: const Text('Paid by: You'),
                    subtitle: const Text(
                      'Other payers require real tripmate invitations',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: _pickDate,
                    leading: const Icon(Icons.calendar_month_outlined,
                        color: teal),
                    title: const Text('Date'),
                    subtitle: Text(
                      _date.day.toString() + '/' +
                          _date.month.toString() + '/' +
                          _date.year.toString(),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                  ),
                  const Divider(),
                  const SizedBox(height: 9),
                  const Text(
                    'Split between',
                    style: TextStyle(
                      color: darkTeal,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  for (final option in const [
                    ('dont_split', "Don't split"),
                    ('everyone', 'Everyone'),
                    ('individuals', 'Selected travelers'),
                  ])
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(option.$2),
                      trailing: Icon(
                        _splitMode == option.$1
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: _splitMode == option.$1 ? teal : muted,
                      ),
                      onTap: () => setState(
                        () => _splitMode = option.$1,
                      ),
                    ),
                  if (_splitMode == 'individuals')
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Number of travelers sharing'),
                        ),
                        IconButton(
                          onPressed: _splitCount <= 1
                              ? null
                              : () => setState(() => _splitCount--),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text(_splitCount.toString()),
                        IconButton(
                          onPressed: _splitCount >= widget.trip.travelers
                              ? null
                              : () => setState(() => _splitCount++),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Text(
                    parsedAmount == null || parsedAmount <= 0
                        ? count.toString() + ' traveler(s)'
                        : formatTripMoney(parsedAmount / count, _currency) +
                            ' per person · ' + count.toString() + ' travelers',
                    style: const TextStyle(
                      color: teal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Splitting records the participant count only. '
                    'Individual balances need collaboration to be enabled.',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 19,
                          width: 19,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Save expense'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
