import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../services/trip_members_service.dart';
import 'trip_members_sheet.dart';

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
    _ => '$currency ',
  };
  return '$prefix${amount.toStringAsFixed(2)}';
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
  final _membersService = TripMembersService();

  static const categories = <String, IconData>{
    'Sightseeing': Icons.account_balance_rounded,
    'Food': Icons.restaurant_rounded,
    'Transport': Icons.directions_car_rounded,
    'Stay': Icons.hotel_rounded,
    'Shopping': Icons.shopping_bag_rounded,
    'Activities': Icons.local_activity_rounded,
    'Other': Icons.receipt_long_rounded,
  };

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  String _currency = 'EUR';
  String _category = 'Sightseeing';
  String _splitMode = 'dont_split';
  String? _paidByMemberId;
  final Set<String> _individualIds = {};
  late DateTime _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _title.text = widget.activity?.title ?? '';
    _date = DateUtils.dateOnly(widget.activity?.date ?? widget.trip.startDate);
    final category = widget.activity?.category?.toLowerCase() ?? '';
    if (category.contains('restaurant') ||
        category.contains('cafe') ||
        category.contains('bar')) {
      _category = 'Food';
    } else if (category.contains('hotel')) {
      _category = 'Stay';
    }
    _currency = widget.preferredCurrency ?? 'EUR';
    _tripStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.trip.id)
        .snapshots();
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  List<TripMember> _members(Map<String, dynamic> tripData) =>
      _membersService.fromTripData(tripData);

  String _payerId(List<TripMember> members) {
    final requested = _paidByMemberId;
    if (requested != null && members.any((member) => member.id == requested)) {
      return requested;
    }
    return members.first.id;
  }

  List<String> _splitIds(List<TripMember> members) {
    final payerId = _payerId(members);
    switch (_splitMode) {
      case 'everyone':
        return members.map((member) => member.id).toList();
      case 'individuals':
        return members
            .where((member) => _individualIds.contains(member.id))
            .map((member) => member.id)
            .toList();
      default:
        return [payerId];
    }
  }

  Future<void> _choosePayer(List<TripMember> members) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Who paid?',
                style: TextStyle(
                  color: darkTeal,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final member in members)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: teal.withValues(alpha: 0.12),
                  child: Text(
                    member.name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(color: teal),
                  ),
                ),
                title: Text(member.name),
                subtitle: member.isOwner ? const Text('You') : null,
                trailing: _payerId(members) == member.id
                    ? const Icon(Icons.check_rounded, color: teal)
                    : null,
                onTap: () => Navigator.pop(sheetContext, member.id),
              ),
            TextButton.icon(
              onPressed: () async {
                Navigator.pop(sheetContext);
                await showTripMembersSheet(context, widget.trip);
              },
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Manage tripmates'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _paidByMemberId = chosen);
    }
  }

  Future<void> _chooseSplit(List<TripMember> members) async {
    String mode = _splitMode;
    final selectedIds = Set<String>.from(_individualIds);
    final result = await showModalBottomSheet<
        ({String mode, Set<String> selected})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final activeIds = mode == 'everyone'
              ? members.map((member) => member.id).toSet()
              : mode == 'dont_split'
                  ? {_payerId(members)}
                  : selectedIds;
          final count = activeIds.length;
          final amount = double.tryParse(
            _amount.text.trim().replaceAll(',', '.'),
          );

          return SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.72,
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(18, 10, 18, 18),
                    child: Text(
                      'Split between',
                      style: TextStyle(
                        color: darkTeal,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  for (final option in const [
                    ('individuals', 'Individuals'),
                    ('everyone', 'Everyone'),
                    ('dont_split', "Don't split"),
                  ])
                    ListTile(
                      title: Text(option.$2),
                      trailing: mode == option.$1
                          ? const Icon(Icons.check_rounded, color: teal)
                          : null,
                      onTap: () {
                        setSheetState(() {
                          mode = option.$1;
                          if (mode == 'individuals' && selectedIds.isEmpty) {
                            selectedIds.add(_payerId(members));
                          }
                        });
                      },
                    ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final member in members)
                          CheckboxListTile(
                            value: activeIds.contains(member.id),
                            controlAffinity: ListTileControlAffinity.trailing,
                            title: Text(
                              member.name +
                                  (member.isOwner ? ' (You)' : ''),
                            ),
                            secondary: CircleAvatar(
                              backgroundColor: teal.withValues(alpha: 0.10),
                              child: Text(
                                member.name.substring(0, 1).toUpperCase(),
                                style: const TextStyle(color: teal),
                              ),
                            ),
                            activeColor: teal,
                            onChanged: mode != 'individuals'
                                ? null
                                : (value) {
                                    setSheetState(() {
                                      if (value == true) {
                                        selectedIds.add(member.id);
                                      } else {
                                        selectedIds.remove(member.id);
                                      }
                                    });
                                  },
                          ),
                        TextButton.icon(
                          onPressed: () async {
                            Navigator.pop(sheetContext);
                            await showTripMembersSheet(context, widget.trip);
                          },
                          icon: const Icon(Icons.person_add_alt_1_rounded),
                          label: const Text('Add tripmate'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 15, 20, 9),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            count == 0
                                ? 'Choose at least one person'
                                : amount == null || amount <= 0
                                    ? '$count person(s)'
                                    : '${formatTripMoney(amount / count, _currency)} /person',
                            style: const TextStyle(
                              color: darkTeal,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text('$count person(s)'),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: count == 0
                            ? null
                            : () => Navigator.pop(
                                  sheetContext,
                                  (mode: mode, selected: selectedIds),
                                ),
                        child: const Text('Done'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _splitMode = result.mode;
        _individualIds
          ..clear()
          ..addAll(result.selected);
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateUtils.dateOnly(widget.trip.startDate),
      lastDate: DateUtils.dateOnly(widget.trip.endDate),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save(List<TripMember> members) async {
    if (_saving) return;
    final amount = double.tryParse(
      _amount.text.trim().replaceAll(',', '.'),
    );
    final title = _title.text.trim();

    if (title.isEmpty || amount == null || amount <= 0 || !amount.isFinite) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an expense and a valid amount.')),
      );
      return;
    }

    final selectedIds = _splitIds(members);
    if (selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one person to split.')),
      );
      return;
    }

    final payerId = _payerId(members);
    final payer = members.firstWhere((member) => member.id == payerId);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      final data = <String, dynamic>{
        'title': title,
        'amount': amount,
        'currency': _currency,
        'category': _category,
        'note': _note.text.trim(),
        'paidByMemberId': payerId,
        'paidByName': payer.name,
        'paidByUid': payer.isOwner ? user.uid : null,
        'splitMode': _splitMode,
        'splitMemberIds': selectedIds,
        'splitMemberNames': {
          for (final member in members)
            if (selectedIds.contains(member.id)) member.id: member.name,
        },
        'splitCount': selectedIds.length,
        'date': Timestamp.fromDate(_date),
        'activityId': widget.activity?.id,
        'activityTitle': widget.activity?.title,
        'createdAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance
          .collection('trips')
          .doc(widget.trip.id)
          .collection('expenses')
          .add(data);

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
    final amount = double.tryParse(_amount.text.replaceAll(',', '.'));

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _tripStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load trip members.'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final tripData = snapshot.data?.data() ?? {};
        final members = _members(tripData);
        final preferred = tripData['budgetCurrency'] as String?;
        if (widget.preferredCurrency == null &&
            preferred != null &&
            !_currencyInitialized) {
          _currency = ['EUR', 'MKD', 'USD', 'GBP'].contains(preferred)
              ? preferred
              : 'EUR';
        }
        _currencyInitialized = true;

        final payer = members.firstWhere(
          (member) => member.id == _payerId(members),
        );
        final splitIds = _splitIds(members);
        final splitSummary = switch (_splitMode) {
          'everyone' => 'Everyone (${splitIds.length})',
          'individuals' => 'Individuals (${splitIds.length})',
          _ => "Don't split",
        };

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.90,
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 7, 15, 12),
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
                        onPressed: _saving ? null : () => _save(members),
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
                      Row(
                        children: [
                          SizedBox(
                            width: 105,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(_currency),
                              initialValue: _currency,
                              decoration: const InputDecoration(
                                labelText: 'Currency',
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'EUR', child: Text('EUR')),
                                DropdownMenuItem(
                                    value: 'MKD', child: Text('MKD')),
                                DropdownMenuItem(
                                    value: 'USD', child: Text('USD')),
                                DropdownMenuItem(
                                    value: 'GBP', child: Text('GBP')),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _currency = value);
                                }
                              },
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
                                labelText: 'Amount',
                                hintText: '0.00',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _title,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          hintText: 'What was this expense for?',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: const InputDecoration(labelText: 'Category'),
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
                      TextField(
                        controller: _note,
                        maxLines: 2,
                        minLines: 1,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          hintText: 'Add notes or a link',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline_rounded,
                            color: teal),
                        title: Text('Paid by: ${payer.name}'),
                        subtitle: payer.isOwner ? const Text('You') : null,
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _choosePayer(members),
                      ),
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.people_outline_rounded,
                            color: teal),
                        title: Text('Split: $splitSummary'),
                        subtitle: Text(
                          splitIds.isEmpty
                              ? 'Choose members'
                              : amount == null || amount <= 0
                                  ? '${splitIds.length} person(s)'
                                  : '${formatTripMoney(amount / splitIds.length, _currency)} per person',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _chooseSplit(members),
                      ),
                      const Divider(),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.calendar_month_outlined,
                            color: teal),
                        title: const Text('Date'),
                        subtitle: Text(
                          '${_date.day}/${_date.month}/${_date.year}',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _pickDate,
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () =>
                            showTripMembersSheet(context, widget.trip),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Manage tripmates'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving ? null : () => _save(members),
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
      },
    );
  }

  bool _currencyInitialized = false;
}
