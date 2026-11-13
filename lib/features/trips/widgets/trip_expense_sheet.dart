import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../services/trip_members_service.dart';
import '../services/trip_expense_payment_service.dart';
import '../services/trip_expense_email_service.dart';
import '../services/trip_expense_auto_email_service.dart';
import 'trip_expense_email_dialog.dart';
import '../services/trip_budget_settings_service.dart';
import 'trip_members_sheet.dart';
import 'trip_currency_picker.dart';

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
  DocumentSnapshot<Map<String, dynamic>>? expense,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await showModalBottomSheet<_ExpenseSaveResult>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        builder: (_) => TripExpenseSheet(
          trip: trip,
          activity: activity,
          preferredCurrency: preferredCurrency,
          expense: expense,
        ),
      );
  if (result == null) return false;
  if (result.delivery != null && messenger != null && messenger.mounted) {
    showAutomaticExpenseEmailResult(messenger.context, result.delivery!,
      messenger: messenger);
  }
  if (context.mounted && result.emails.isNotEmpty) {
    await showExpenseUpdateEmails(context, result.emails);
  }
  return true;
}

class _ExpenseSaveResult {
  const _ExpenseSaveResult({this.emails = const [], this.delivery});
  final List<ExpenseUpdateEmail> emails;
  final AutomaticExpenseEmailResult? delivery;
}

class TripExpenseSheet extends StatefulWidget {
  const TripExpenseSheet({
    super.key,
    required this.trip,
    this.activity,
    this.preferredCurrency,
    this.expense,
  });

  final Trip trip;
  final ItineraryActivity? activity;
  final String? preferredCurrency;
  final DocumentSnapshot<Map<String, dynamic>>? expense;

  @override
  State<TripExpenseSheet> createState() => _TripExpenseSheetState();
}

class _TripExpenseSheetState extends State<TripExpenseSheet> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);

  final _amount = TextEditingController();
  final _title = TextEditingController();
  final _note = TextEditingController();
  final _membersService = TripMembersService();
  final _budgetSettings = TripBudgetSettingsService();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _settingsStream;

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
  String? _legacyPayerName;
  String? _legacyPayerUid;
  bool _hasLegacySplit = false;
  bool _preserveSavedEveryone = false;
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

    final existing = widget.expense?.data();
    if (existing != null) {
      final previousAmount = tripExpenseAmount(existing);
      _amount.text = previousAmount > 0
          ? previousAmount.toStringAsFixed(2)
          : '';
      _title.text = existing['title']?.toString() ?? '';
      _note.text = existing['note']?.toString() ?? '';
      _currency = tripExpenseCurrency(existing);

      final previousCategory = existing['category'] as String?;
      if (previousCategory != null && previousCategory.trim().isNotEmpty) {
        _category = previousCategory;
      }

      final previousDate = existing['date'];
      if (previousDate is Timestamp) {
        _date = DateUtils.dateOnly(previousDate.toDate());
      }

      final mode = existing['splitMode'] as String?;
      if (mode == 'everyone' ||
          mode == 'individuals' ||
          mode == 'dont_split') {
        _splitMode = mode!;
      }
      _paidByMemberId = existing['paidByMemberId'] as String?;
      _legacyPayerName = existing['paidByName'] as String?;
      _legacyPayerUid = existing['paidByUid'] as String?;

      final savedIds = existing['splitMemberIds'];
      if (savedIds is List) {
        _individualIds.addAll(savedIds.whereType<String>());
        _preserveSavedEveryone = _splitMode == 'everyone';
      } else {
        _hasLegacySplit = true;
        if (_splitMode == 'individuals') {
          _individualIds.clear();
        }
      }
    }

    _settingsStream = _budgetSettings.watch(widget.trip.id);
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

  String? get _currentUid => FirebaseAuth.instance.currentUser?.uid;

  List<TripMember> _members(Map<String, dynamic> tripData) {
    final roster = _membersService.fromTripData(tripData);
    return roster.where((member) =>
        member.isActive ||
        (widget.expense != null &&
            (member.matchesId(_paidByMemberId) ||
                member.matchesId(_legacyPayerUid) ||
                _individualIds.any(member.matchesId)))).toList();
  }

  String _payerId(List<TripMember> members) {
    final requested = canonicalTripMemberId(members, _paidByMemberId);
    if (requested != null) return requested;

    final oldUid = canonicalTripMemberId(members, _legacyPayerUid);
    if (oldUid != null) return oldUid;
    final oldName = _legacyPayerName?.trim().toLowerCase();
    if (oldName != null && oldName.isNotEmpty) {
      for (final member in members) {
        if (member.name.toLowerCase() == oldName) return member.id;
      }
    }
    for (final member in members) {
      if (member.isCurrentUser(_currentUid)) return member.id;
    }
    return members.first.id;
  }

  List<String> _splitIds(List<TripMember> members) {
    final payerId = _payerId(members);
    switch (_splitMode) {
      case 'everyone':
        if (!_preserveSavedEveryone) {
          return members.where((member) => member.isActive)
              .map((member) => member.id).toList();
        }
        return members.where((member) => _individualIds.any(member.matchesId))
            .map((member) => member.id).toList();
      case 'individuals':
        return members
            .where((member) => _individualIds.any(member.matchesId))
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
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.62,
          child: Column(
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
            Expanded(
              child: ListView(
                children: [
                  for (final member in members)
                    ListTile(
                leading: CircleAvatar(
                  backgroundColor: teal.withValues(alpha: 0.12),
                  child: Text(
                    member.initial,
                    style: const TextStyle(color: teal),
                  ),
                ),
                title: Text(member.labelFor(_currentUid)),
                subtitle: member.email == null ? null : Text(member.email!),
                trailing: _payerId(members) == member.id
                    ? const Icon(Icons.check_rounded, color: teal)
                    : null,
                onTap: () => Navigator.pop(sheetContext, member.id),
                    ),
                ],
              ),
            ),
            if (widget.trip.isOwner)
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
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _paidByMemberId = chosen);
    }
  }

  Future<void> _chooseSplit(List<TripMember> members) async {
    String mode = _splitMode;
    final selectedIds = _splitIds(members).toSet();
    if (mode == 'dont_split') selectedIds.clear();
    var preserveEveryone = _preserveSavedEveryone;
    final result = await showModalBottomSheet<
        ({String mode, Set<String> selected, bool preserveEveryone})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final activeIds = mode == 'everyone'
              ? (preserveEveryone ? selectedIds :
                  members.where((member) => member.isActive).map((member) => member.id).toSet())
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
                          preserveEveryone = false;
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
                              member.labelFor(_currentUid),
                            ),
                            secondary: CircleAvatar(
                              backgroundColor: teal.withValues(alpha: 0.10),
                              child: Text(
                                member.initial,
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
                        if (widget.trip.isOwner)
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
                                  (mode: mode, selected: mode == 'everyone' ? activeIds : selectedIds,
                                    preserveEveryone: preserveEveryone),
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
        _preserveSavedEveryone = result.preserveEveryone;
        _individualIds
          ..clear()
          ..addAll(result.selected);
      });
    }
  }

  Future<void> _pickDate() async {
    final firstDate = DateUtils.dateOnly(widget.trip.startDate);
    final lastDate = DateUtils.dateOnly(widget.trip.endDate);
    final safeInitialDate = _date.isBefore(firstDate)
        ? firstDate
        : _date.isAfter(lastDate)
            ? lastDate
            : _date;

    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitialDate,
      firstDate: firstDate,
      lastDate: lastDate,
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
        'paidByUid': payer.accountUid,
        'splitMode': _splitMode,
        'splitMemberIds': selectedIds,
        'splitMemberNames': {
          for (final member in members)
            if (selectedIds.contains(member.id)) member.id: member.name,
        },
        'splitCount': selectedIds.length,
        'date': Timestamp.fromDate(_date),
      };

      final emails = widget.expense == null
          ? buildExpenseUpdateEmails(
              expense: data, members: members,
              tripTitle: widget.trip.displayTitle, senderUid: user.uid)
          : <ExpenseUpdateEmail>[];

      AutomaticExpenseEmailResult? delivery;
      if (widget.expense == null) {
        data['createdByUid'] = user.uid;
        data['activityId'] = widget.activity?.id;
        data['activityTitle'] = widget.activity?.title;
        data['createdAt'] = FieldValue.serverTimestamp();
        data['settledMemberIds'] = <String>[];
        data['paymentReports'] = <String, dynamic>{};

        final created = await FirebaseFirestore.instance
            .collection('trips')
            .doc(widget.trip.id)
            .collection('expenses')
            .add(data);
        // The expense is committed before asking the mail service to send.
        // Email failures never cause another expense to be created.
        if (emails.isEmpty) {
          delivery = const AutomaticExpenseEmailResult('no_recipients');
          debugPrint('[Expense email] skipped: no eligible budget-only debtor');
        } else if (!TripExpenseAutoEmailService.configured) {
          delivery = const AutomaticExpenseEmailResult('not_configured');
          debugPrint('[Expense email] skipped: EXPENSE_EMAIL_ENDPOINT is missing or invalid');
        } else {
          delivery = await TripExpenseAutoEmailService().send(
            tripId: widget.trip.id, expenseId: created.id);
        }
      } else {
        data['updatedAt'] = FieldValue.serverTimestamp();
        final ref = widget.expense!.reference;
        await FirebaseFirestore.instance.runTransaction((transaction) async {
          final latest = (await transaction.get(ref)).data();
          if (latest == null) throw StateError('Expense unavailable.');
          data['settledMemberIds'] = retainedSettlements(latest, data, members);
          if (!sameExpenseAllocation(latest, data, members)) {
            data['paymentReports'] = <String, dynamic>{};
          }
          transaction.update(ref, data);
        });
      }

      if (mounted) {
        Navigator.pop(context, _ExpenseSaveResult(
          emails: delivery?.code == 'not_configured' ? emails : const [],
          delivery: delivery));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save expense: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteExpense() async {
    final expense = widget.expense;
    if (expense == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: const Text('This expense will be removed from your trip.'),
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

    setState(() => _saving = true);
    try {
      await expense.reference.delete();
      if (mounted) Navigator.pop(context, const _ExpenseSaveResult());
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete expense: $error')),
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

        final tripData = snapshot.data?.data();
        if (tripData == null || !Trip.fromMap(widget.trip.id, tripData).canEditExpenses) {
          return const Center(child: Text('You do not have permission to edit expenses.'));
        }
        final members = _members(tripData);
        if (members.isEmpty) {
          return const Center(child: Text('No trip members available.'));
        }
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _settingsStream,
          builder: (context, settingsSnapshot) {
            if (!settingsSnapshot.hasData && !settingsSnapshot.hasError) {
              return const Center(child: CircularProgressIndicator());
            }
            final settings = _budgetSettings.merged(tripData,
                settingsSnapshot.hasError ? null : settingsSnapshot.data?.data());
            final preferred = settings['budgetCurrency'] as String?;
        if (widget.expense == null &&
            widget.preferredCurrency == null &&
            preferred != null &&
            !_currencyInitialized) {
          _currency = preferred;
        }
        _currencyInitialized = true;

        final payer = members.firstWhere(
          (member) => member.id == _payerId(members),
        );
        final splitIds = _splitIds(members);
        final splitSummary = switch (_splitMode) {
          'everyone' => '${_preserveSavedEveryone ? 'Saved group' : 'Everyone'} (${splitIds.length})',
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
                      Expanded(
                        child: Text(
                          widget.expense == null
                              ? 'Add expense'
                              : 'Edit expense',
                          style: const TextStyle(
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
                            child: OutlinedButton(
                              onPressed: () async {
                                final code = await showTripCurrencyPicker(
                                  context, _currency,
                                );
                                if (code != null && mounted) {
                                  setState(() => _currency = code);
                                }
                              },
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_currency),
                                  const Icon(Icons.arrow_drop_down),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _amount,
                              autofocus: widget.expense == null,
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
                          if (!categories.containsKey(_category))
                            DropdownMenuItem(
                              value: _category,
                              child: Text(_category),
                            ),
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
                        title: Text('Paid by: ${payer.labelFor(_currentUid)}'),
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
                      if (widget.expense == null)
                        Builder(builder: (context) {
                          final count = members.where((member) =>
                            member.isActive && member.accountUid == null &&
                            !member.isOwner && member.id != payer.id &&
                            splitIds.contains(member.id) &&
                            isValidBudgetParticipantEmail(member.email ?? '')).length;
                          if (count == 0) return const SizedBox.shrink();
                          final configured = TripExpenseAutoEmailService.configured;
                          return Container(
                            margin: const EdgeInsets.symmetric(vertical: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F7FA),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(configured ? Icons.mark_email_read_outlined
                                    : Icons.info_outline, color: teal, size: 20),
                                const SizedBox(width: 9),
                                Expanded(child: Text(configured
                                  ? 'Expense email: $count budget-only recipient(s). Emails will be submitted when you save.'
                                  : 'Automatic email is not connected. Set EXPENSE_EMAIL_ENDPOINT and restart the app.',
                                  style: const TextStyle(color: darkTeal, fontSize: 12, height: 1.4))),
                              ],
                            ),
                          );
                        }),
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
                      if (widget.trip.isOwner)
                      TextButton.icon(
                        onPressed: () =>
                            showTripMembersSheet(context, widget.trip),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Manage tripmates'),
                      ),
                      if (widget.expense != null)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(0, 8, 0, 12),
                          child: Text('Changing the payer, currency, amount or split may reset confirmed payments. Review payment status after saving.',
                              style: TextStyle(color: Color(0xFF527487), fontSize: 12)),
                        ),
                      if (widget.expense != null && _hasLegacySplit)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(0, 8, 0, 12),
                          child: Text(
                            'This older expense was saved without individual '
                            'participant details. Review Paid by and Split '
                            'before saving changes.',
                            style: TextStyle(
                              color: Color(0xFF956317),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      if (widget.expense != null) ...[
                        const Divider(),
                        Center(
                          child: TextButton.icon(
                            onPressed: _saving ? null : _deleteExpense,
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('Delete expense'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                            ),
                          ),
                        ),
                      ],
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
                          : Text(
                              widget.expense == null
                                  ? 'Save expense'
                                  : 'Save changes',
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
          },
        );
      },
    );
  }

  bool _currencyInitialized = false;
}
