import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../shared/widgets/waypoint_action_dialog.dart';

import '../services/trip_exchange_rates.dart';

import '../models/trip.dart';
import '../models/trip_reservation.dart';
import '../services/trip_reservation_service.dart';
import '../models/budget_expense_group.dart';
import '../models/budget_city_spending.dart';
import '../models/personal_trip_budget.dart';
import '../services/personal_trip_budget_service.dart';
import '../services/personal_expense_service.dart';
import '../models/itinerary_activity.dart';
import '../services/itinerary_service.dart';
import '../../home/services/profile_push_service.dart';
import '../services/trip_members_service.dart';
import '../services/trip_expense_payment_service.dart';
import '../services/trip_budget_settings_service.dart';
import 'trip_expense_sheet.dart';
import 'trip_members_sheet.dart';
import 'trip_currency_picker.dart';
import 'budget_compact_sections.dart';
import 'trip_ui_style.dart';

enum _ExpenseSort { newest, oldest, lowest, highest, category }

class TripBudgetTab extends StatefulWidget {
  const TripBudgetTab({super.key, required this.trip});

  final Trip trip;

  @override
  State<TripBudgetTab> createState() => _TripBudgetTabState();
}

class _TripBudgetTabState extends State<TripBudgetTab> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);

  final _membersService = TripMembersService();
  final _budgetSettings = TripBudgetSettingsService();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _settingsStream;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>>
  _personalTargetStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _privateExpenses;
  bool _savingPersonalTarget = false;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _expenseStream;
  late final Stream<List<TripReservation>> _reservations;
  late final Stream<List<ItineraryActivity>> _activities;
  String? _cityFilter;
  bool _showMyBudget = true;
  Trip? _liveTrip;

  Trip get _currentTrip => _liveTrip ?? widget.trip;
  String? _personalCurrency;
  final _personalBudgetService = PersonalTripBudgetService();
  String? _categoryFilter;
  String? _payerFilter;
  DateTimeRange? _dateFilter;

  bool get _hasFilters =>
      _categoryFilter != null ||
      _payerFilter != null ||
      _dateFilter != null ||
      _cityFilter != null;

  String _currency = 'EUR';
  String? _lastSavedCurrency;
  bool _currencyChosenLocally = false;
  bool _showBreakdown = false;
  TripExchangeRates _rates = TripExchangeRates.fallback;
  bool _loadingRates = true;

  double? _converted(Map<String, dynamic> data) => _rates.convert(
    tripExpenseAmount(data),
    tripExpenseCurrency(data),
    _currency,
  );

  Future<void> _loadRates() async {
    final rates = await TripExchangeRates.load();
    if (!mounted) return;
    setState(() {
      _rates = rates;
      _loadingRates = false;
    });
  }

  _ExpenseSort _sort = _ExpenseSort.newest;

  DateTime _expenseDate(Map<String, dynamic> data) {
    final value = data['date'] ?? data['createdAt'];
    return value is Timestamp
        ? value.toDate()
        : DateTime.fromMillisecondsSinceEpoch(0);
  }

  int _compareExpenses(Map<String, dynamic> a, Map<String, dynamic> b) {
    final dateOrder = _expenseDate(a).compareTo(_expenseDate(b));
    switch (_sort) {
      case _ExpenseSort.newest:
        return -dateOrder;
      case _ExpenseSort.oldest:
        return dateOrder;
      case _ExpenseSort.category:
        final categoryOrder = (a['category']?.toString() ?? 'Other')
            .toLowerCase()
            .compareTo((b['category']?.toString() ?? 'Other').toLowerCase());
        return categoryOrder == 0 ? -dateOrder : categoryOrder;
      case _ExpenseSort.lowest:
      case _ExpenseSort.highest:
        final currencyOrder = tripExpenseCurrency(a)
            .compareTo(tripExpenseCurrency(b));
        if (currencyOrder != 0) return currencyOrder;
        final amountOrder = tripExpenseAmount(a)
            .compareTo(tripExpenseAmount(b));
        return _sort == _ExpenseSort.lowest ? amountOrder : -amountOrder;
    }
  }

  DocumentReference<Map<String, dynamic>> get _tripDocument =>
      FirebaseFirestore.instance.collection('trips').doc(widget.trip.id);

  @override
  void initState() {
    super.initState();
    _tripStream = _tripDocument.snapshots();
    _profileStream = FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .snapshots();
    _settingsStream = _budgetSettings.watch(widget.trip.id);
    _personalTargetStream = _personalBudgetService.watch(widget.trip.id);
    _privateExpenses = PersonalExpenseService().watch(widget.trip.id);
    _loadRates();
    _reservations = TripReservationService().watch(widget.trip.id);
    _activities = ItineraryService().getActivities(widget.trip.id);
    _expenseStream = _tripDocument.collection('expenses').snapshots();
  }

  double _budget(Map<String, dynamic> data, {String? currency}) {
    final code = currency ?? _currency;
    final budgets = data['budgetTargets'];
    if (budgets is Map && budgets[code] is num) {
      return (budgets[code] as num).toDouble();
    }
    if (code == 'EUR') {
      return (data['budgetTargetEUR'] as num?)?.toDouble() ?? 0;
    }
    return 0;
  }

  Future<void> _changeCurrency(String currency) async {
    setState(() {
      _currency = currency;
      _currencyChosenLocally = true;
    });
    if (!_currentTrip.canEditExpenses) return;
    try {
      await _budgetSettings.update(widget.trip.id, {
        'budgetCurrency': currency,
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update the currency.')),
      );
    }
  }

  Future<void> _editBudget(double current) async {
    if (!_currentTrip.canEditExpenses) return;
    final currency = _currency;
    final formKey = GlobalKey<FormState>();
    final initialValue = current > 0 ? current.toStringAsFixed(2) : '';
    var input = initialValue;

    double? parseAmount(String value) =>
        double.tryParse(value.trim().replaceAll(',', '.'));

    final result = await showDialog<double>(
      context: context,
      builder: (dialogContext) => WaypointActionDialog(
        title: 'Planned trip budget',
        description: 'Set the total amount for this trip.',
        icon: Icons.account_balance_wallet_outlined,
        primaryLabel: 'Save',
        onConfirm: () {
          if (formKey.currentState?.validate() != true) {
            return;
          }
          final amount = parseAmount(input);
          if (amount != null) {
            Navigator.pop(dialogContext, amount);
          }
        },
        children: [
          Form(
            key: formKey,
            child: TextFormField(
              initialValue: initialValue,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: 'Budget ($currency)'),
              onChanged: (value) => input = value,
              validator: (value) {
                final amount = parseAmount(value ?? '');
                if (amount == null || amount < 0 || !amount.isFinite) {
                  return 'Enter a valid amount.';
                }
                return null;
              },
            ),
          ),
        ],
      ),
    );

    if (result == null || !mounted) return;
    try {
      await _budgetSettings.update(widget.trip.id, {
        'budgetTargets': {currency: result},
        'budgetCurrency': currency,
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save budget: $error')));
    }
  }

  Future<void> _deleteExpense(
    QueryDocumentSnapshot<Map<String, dynamic>> expense,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => WaypointActionDialog(
        icon: Icons.delete_outline_rounded,
        destructive: true,
        title: 'Delete expense?',
        description:
            'Remove this expense from the trip? '
            'This change cannot be undone.',
        primaryLabel: 'Delete',
        onCancel: () => Navigator.pop(dialogContext, false),
        onConfirm: () => Navigator.pop(dialogContext, true),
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

  void _groupBalances(
    Map<String, dynamic> tripData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
  ) {
    final members = _membersService.fromTripData(tripData);
    final net = {for (final member in members) member.id: 0.0};
    var legacyCount = 0;
    var unassignedTotal = 0.0;
    var unassignedPortions = 0;

    for (final expense in expenses) {
      final data = expense.data();
      if (tripExpenseCurrency(data) != _currency) continue;
      final payment = expensePayment(data, members);
      if (payment == null) {
        legacyCount++;
        continue;
      }
      unassignedTotal += payment.unassignedAmount;
      unassignedPortions += payment.unassignedCount;
      for (final entry in payment.shares.entries) {
        if (payment.isPaid(entry.key)) continue;
        net[payment.payerId] = net[payment.payerId]! + entry.value;
        net[entry.key] = net[entry.key]! - entry.value;
      }
    }

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.66,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Group balances',
                style: TextStyle(
                  color: darkTeal,
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 13),
              child: Text(
                'Outstanding reimbursements, after recorded payments ($_currency).',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ),
            const Divider(height: 1),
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
                      title: Text(
                        member.labelFor(FirebaseAuth.instance.currentUser?.uid),
                        style: const TextStyle(
                          color: darkTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        net[member.id]! > 0.005
                            ? 'Should receive'
                            : net[member.id]! < -0.005
                            ? 'Owes'
                            : 'Settled',
                      ),
                      trailing: Text(
                        formatTripMoney(net[member.id]!.abs(), _currency),
                        style: TextStyle(
                          color: net[member.id]! < -0.005
                              ? Colors.deepOrange
                              : teal,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  if (unassignedPortions > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
                      child: Text(
                        '$unassignedPortions unassigned portions · '
                        '${formatTripMoney(unassignedTotal, _currency)} '
                        'not included in member balances.',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                  if (legacyCount > 0)
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        '$legacyCount older expense(s) have no saved '
                        'member allocation, so they are not included '
                        'in balances.',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 22),
              child: Text(
                'Balances reflect outstanding shares. Mark a share paid '
                'after reimbursement to update these totals.',
                style: TextStyle(color: muted, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openExpense(
    QueryDocumentSnapshot<Map<String, dynamic>> expense,
  ) async {
    await showTripExpenseSheet(context, trip: _currentTrip, expense: expense);
  }

  Future<void> _addExpense({String? currency, bool personal = false}) async {
    await showTripExpenseSheet(
      context,
      trip: _currentTrip,
      preferredCurrency: currency ?? _currency,
      personalByDefault: personal,
      fixedExpenseType: true,
    );
  }

  Future<void> _showOutstanding(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
    List<TripMember> members,
  ) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final selected =
        await showModalBottomSheet<QueryDocumentSnapshot<Map<String, dynamic>>>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (sheetContext) => SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.65,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Payments to review',
                    style: TextStyle(
                      color: darkTeal,
                      fontWeight: FontWeight.w800,
                      fontSize: 21,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final expense in expenses)
                        if (needsPaymentAttention(
                          expense.data(),
                          members,
                          uid,
                          canConfirm: _currentTrip.canEditExpenses,
                        ))
                          ListTile(
                            leading: const Icon(
                              Icons.receipt_long_outlined,
                              color: teal,
                            ),
                            title: Text(
                              expense.data()['title']?.toString() ?? 'Expense',
                            ),
                            subtitle: Text(
                              formatTripMoney(
                                tripExpenseAmount(expense.data()),
                                tripExpenseCurrency(expense.data()),
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.pop(sheetContext, expense),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
    if (selected != null && mounted) {
      await _showPayments(selected, members);
    }
  }

  Future<void> _showPayments(
    QueryDocumentSnapshot<Map<String, dynamic>> expense,
    List<TripMember> members,
  ) async {
    final stream = expense.reference.snapshots();
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * 0.68,
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text('Payment details are unavailable.'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data?.data();
            if (data == null) {
              return const Center(child: Text('Expense unavailable.'));
            }
            final payment = expensePayment(data, members);
            if (payment == null) {
              return const Center(
                child: Text(
                  'This expense has no saved participant allocation.',
                ),
              );
            }
            final payer = members.firstWhere(
              (member) => member.id == payment.payerId,
            );
            final uid = FirebaseAuth.instance.currentUser?.uid;
            final canConfirm = _currentTrip.canEditExpenses;
            Future<void> updateStatus(Future<void> Function() action) async {
              try {
                await action();
              } catch (_) {
                if (!sheetContext.mounted) return;
                ScaffoldMessenger.of(sheetContext).showSnackBar(
                  const SnackBar(
                    content: Text('Could not update payment status.'),
                  ),
                );
              }
            }

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data['title']?.toString() ?? 'Expense',
                        style: const TextStyle(
                          color: darkTeal,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Paid by: ${payer.name} · ${formatTripMoney(tripExpenseAmount(data), payment.currency)}',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${payment.peopleCount} people sharing this expense',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                      if (payment.unassignedCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${payment.unassignedCount} unassigned '
                            '${payment.unassignedCount == 1 ? 'person' : 'people'} · '
                            '${formatTripMoney(payment.unassignedAmount, payment.currency)} '
                            'not charged to listed members',
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        canConfirm
                            ? 'Editors can report payments and confirm settlement.'
                            : 'Payment status is view-only for this trip.',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    children: [
                      for (final member in members)
                        if (payment.shares.containsKey(member.id))
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: teal.withValues(alpha: 0.12),
                              child: Text(member.initial),
                            ),
                            title: Text(
                              member.labelFor(
                                FirebaseAuth.instance.currentUser?.uid,
                              ),
                            ),
                            subtitle: Text(
                              '${formatTripMoney(payment.shares[member.id]!, payment.currency)} · '
                              '${member.id == payment.payerId
                                  ? 'Original payer'
                                  : payment.isPaid(member.id)
                                  ? 'Paid'
                                  : payment.isReported(member)
                                  ? 'Awaiting confirmation'
                                  : 'Unpaid'}'
                              '${payment.coveredPeople[member.id]?.isNotEmpty == true ? '\nAlso covers: ${payment.coveredPeople[member.id]!.join(', ')}' : ''}',
                              maxLines: 3,
                              style: TextStyle(
                                color: payment.isPaid(member.id)
                                    ? teal
                                    : Colors.deepOrange,
                              ),
                            ),
                            trailing: member.id == payment.payerId
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: teal,
                                  )
                                : canConfirm &&
                                      member.isCurrentUser(uid) &&
                                      !payment.isPaid(member.id)
                                ? TextButton(
                                    onPressed: () => updateStatus(
                                      () => reportTripExpensePayment(
                                        expense.reference,
                                        members,
                                        !payment.isReported(member),
                                      ),
                                    ),
                                    child: Text(
                                      payment.isReported(member)
                                          ? 'Undo report'
                                          : 'I paid',
                                    ),
                                  )
                                : canConfirm
                                ? PopupMenuButton<String>(
                                    tooltip: 'Payment status',
                                    onSelected: (value) => updateStatus(
                                      () => setTripExpenseSettled(
                                        expense.reference,
                                        members,
                                        member.id,
                                        value == 'paid',
                                      ),
                                    ),
                                    itemBuilder: (_) => [
                                      if (!payment.isPaid(member.id))
                                        const PopupMenuItem(
                                          value: 'paid',
                                          child: Text('Confirm paid'),
                                        ),
                                      if (payment.isPaid(member.id) ||
                                          payment.isReported(member))
                                        const PopupMenuItem(
                                          value: 'unpaid',
                                          child: Text('Mark unpaid'),
                                        ),
                                    ],
                                    child: Icon(
                                      payment.isPaid(member.id)
                                          ? Icons.check_circle_outline
                                          : Icons.more_horiz,
                                      color: payment.isPaid(member.id)
                                          ? teal
                                          : Colors.deepOrange,
                                    ),
                                  )
                                : Icon(
                                    payment.isPaid(member.id)
                                        ? Icons.check_circle_outline
                                        : Icons.pending_outlined,
                                    color: payment.isPaid(member.id)
                                        ? teal
                                        : Colors.deepOrange,
                                  ),
                          ),
                    ],
                  ),
                ),
                if (!canConfirm)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Only trip editors can update payment status.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  bool _matchesFilters(Map<String, dynamic> data, List<TripMember> members) {
    if (_categoryFilter != null &&
        (data['category'] ?? 'Other') != _categoryFilter) {
      return false;
    }
    if (_payerFilter != null) {
      final payer = canonicalTripMemberId(
        members,
        data['paidByMemberId'] as String? ?? data['paidByUid'] as String?,
      );
      if (payer != _payerFilter) return false;
    }
    final range = _dateFilter;
    if (range != null) {
      final day = DateUtils.dateOnly(_expenseDate(data));
      if (day.isBefore(range.start) || day.isAfter(range.end)) return false;
    }
    return true;
  }

  Future<void> _openFilters(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
    List<TripMember> members,
  ) async {
    final categories =
        expenses
            .map((e) => e.data()['category'] as String? ?? 'Other')
            .toSet()
            .toList()
          ..sort();
    var category = _categoryFilter;
    var payer = _payerFilter;
    var range = _dateFilter;
    var city = _cityFilter;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheet) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Filter expenses',
                  style: TextStyle(
                    color: darkTeal,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: category ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: UnderlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('All categories'),
                    ),
                    if (category != null && !categories.contains(category))
                      DropdownMenuItem(
                        value: category!,
                        child: Text(category!),
                      ),
                    for (final value in categories)
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: (value) =>
                      update(() => category = value == '' ? null : value),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: payer ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Paid by',
                    border: UnderlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Everyone')),
                    if (payer != null && !members.any((m) => m.id == payer))
                      DropdownMenuItem(
                        value: payer!,
                        child: const Text('Previous tripmate'),
                      ),
                    for (final member in members)
                      DropdownMenuItem(
                        value: member.id,
                        child: Text(
                          member.labelFor(
                            FirebaseAuth.instance.currentUser?.uid,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      update(() => payer = value == '' ? null : value),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.calendar_month_outlined,
                    color: teal,
                  ),
                  title: const Text('Expense dates'),
                  subtitle: Text(
                    range == null
                        ? 'All dates'
                        : '${MaterialLocalizations.of(context).formatShortDate(range!.start)} – ${MaterialLocalizations.of(context).formatShortDate(range!.end)}',
                  ),
                  trailing: range == null
                      ? const Icon(Icons.chevron_right)
                      : IconButton(
                          onPressed: () => update(() => range = null),
                          icon: const Icon(Icons.close),
                        ),
                  onTap: () async {
                    final dates =
                        expenses.map((e) => _expenseDate(e.data())).toList()
                          ..sort();
                    final earliest = dates.isEmpty
                        ? widget.trip.startDate
                        : dates.first;
                    final latest = dates.isEmpty
                        ? widget.trip.endDate
                        : dates.last;
                    final first = DateUtils.dateOnly(
                      earliest.isBefore(widget.trip.startDate)
                          ? earliest
                          : widget.trip.startDate,
                    );
                    final last = DateUtils.dateOnly(
                      latest.isAfter(widget.trip.endDate)
                          ? latest
                          : widget.trip.endDate,
                    );
                    final initial = range;
                    final validInitial =
                        initial != null &&
                            !initial.start.isBefore(first) &&
                            !initial.end.isAfter(last)
                        ? initial
                        : null;
                    final selected = await showDateRangePicker(
                      context: context,
                      firstDate: first,
                      lastDate: last,
                      initialDateRange: validInitial,
                    );
                    if (selected != null && context.mounted) {
                      update(() => range = selected);
                    }
                  },
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => Navigator.pop(sheet, true),
                  child: const Text('Apply filters'),
                ),
                TextButton(
                  onPressed: () {
                    category = null;
                    payer = null;
                    range = null;
                    city = null;
                    Navigator.pop(sheet, true);
                  },
                  child: const Text('Clear filters'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || applied != true) return;
    setState(() {
      _categoryFilter = category;
      _payerFilter = payer;
      _dateFilter = range;
      _cityFilter = city;
    });
  }

  double? _groupAmount(
    BudgetExpenseGroup<QueryDocumentSnapshot<Map<String, dynamic>>> group,
  ) {
    var total = 0.0;
    for (final expense in group.items) {
      final amount = _converted(expense.data());
      if (amount == null) return null;
      total += amount;
    }
    return total;
  }

  Widget _groupedExpenses(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
    List<TripMember> members,
    Map<String, TripReservation> reservations,
    bool reservationError,
  ) {
    // Preserve the original reservation-based grouping before categorizing.
    // This avoids splitting a booking's linked expense documents.
    final groups = groupBudgetExpenses(expenses, dataFor: (e) => e.data());
    String title(
      BudgetExpenseGroup<QueryDocumentSnapshot<Map<String, dynamic>>> group,
    ) {
      final booking = reservations[group.reservationId];
      return booking?.title ?? group.fallbackTitle;
    }

    groups.sort((a, b) {
      if (_sort == _ExpenseSort.lowest || _sort == _ExpenseSort.highest) {
        final first = _groupAmount(a), second = _groupAmount(b);
        if (first == null || second == null) {
          if (first != second) return first == null ? 1 : -1;
        } else {
          final order = first.compareTo(second);
          if (order != 0) return _sort == _ExpenseSort.lowest ? order : -order;
        }
      } else if (_sort == _ExpenseSort.category) {
        final first =
            reservations[a.reservationId]?.type.expenseCategory ?? a.category;
        final second =
            reservations[b.reservationId]?.type.expenseCategory ?? b.category;
        final order = first.compareTo(second);
        if (order != 0) return order;
      }
      final order = a.latestDate.compareTo(b.latestDate);
      return _sort == _ExpenseSort.oldest
          ? a.earliestDate.compareTo(b.earliestDate)
          : -order;
    });

    final categories =
        <
          String,
          List<BudgetExpenseGroup<QueryDocumentSnapshot<Map<String, dynamic>>>>
        >{};
    for (final group in groups) {
      final category =
          reservations[group.reservationId]?.type.expenseCategory ??
          group.category;
      categories.putIfAbsent(category, () => []).add(group);
    }
    // Groups are already sorted by date or amount. Preserve the order of
    // their first appearance so the selected sort visibly changes the list.
    final orderedCategories = orderedBudgetCategories(
      categories.keys,
      alphabetically: _sort == _ExpenseSort.category,
    );

    return Column(
      children: [
        if (reservationError)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Reservation names unavailable. Linked expenses are still grouped.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ),
        for (var i = 0; i < orderedCategories.length; i++)
          Builder(
            builder: (context) {
              final category = orderedCategories[i];
              final categoryGroups = categories[category]!;
              final entries = [
                for (final group in categoryGroups) ...group.items,
              ];
              var subtotal = 0.0;
              var unavailable = 0;
              var estimated = false;
              for (final item in entries) {
                final data = item.data();
                final amount = _converted(data);
                if (amount == null) {
                  unavailable++;
                } else {
                  subtotal += amount;
                  if (tripExpenseCurrency(data) != _currency) estimated = true;
                }
              }
              return BudgetCategorySection(
                categoryKey: 'shared_$category',
                title: budgetCategoryDisplayName(category),
                total: _categorySubtotal(
                  subtotal,
                  _currency,
                  missing: unavailable,
                  count: entries.length,
                  estimated: estimated,
                ),
                unconvertedCount: unavailable,
                initiallyExpanded: i == 0,
                children: [
                  for (final group in categoryGroups)
                    if (group.reservationId == null)
                      _expenseRow(group.items.single, members)
                    else
                      _reservationGroup(
                        group,
                        title(group),
                        reservations[group.reservationId],
                        members,
                      ),
                ],
              );
            },
          ),
      ],
    );
  }

  String _categorySubtotal(
    double amount,
    String currency, {
    required int missing,
    required int count,
    bool estimated = false,
  }) {
    if (missing == count) return '—';
    final prefix = missing > 0
        ? '≥ '
        : estimated
        ? '≈ '
        : '';
    return '$prefix${formatTripMoney(amount, currency)}';
  }

  Widget _personalCategories(
    List<PersonalBudgetEntry<QueryDocumentSnapshot<Map<String, dynamic>>>> rows,
    List<TripMember> members,
    String currency, {
    required bool solo,
  }) {
    final categories =
        <
          String,
          List<PersonalBudgetEntry<QueryDocumentSnapshot<Map<String, dynamic>>>>
        >{};
    for (final entry in rows) {
      final category = entry.item.data()['category'] as String? ?? 'Other';
      categories.putIfAbsent(category, () => []).add(entry);
    }
    final orderedCategories = categories.keys.toList()
      ..sort((a, b) {
        final comparison = budgetCategoryRank(a)
            .compareTo(budgetCategoryRank(b));
        return comparison == 0 ? a.compareTo(b) : comparison;
      });
    return Column(
      children: [
        for (var i = 0; i < orderedCategories.length; i++)
          Builder(
            builder: (context) {
              final category = orderedCategories[i];
              final entries = categories[category]!;
              var subtotal = 0.0;
              var unavailable = 0;
              var estimated = false;
              for (final entry in entries) {
                final amount = _rates.convert(
                  entry.share.amount,
                  entry.share.currency,
                  currency,
                );
                if (amount == null) {
                  unavailable++;
                } else {
                  subtotal += amount;
                  if (entry.share.currency != currency) estimated = true;
                }
              }
              return BudgetCategorySection(
                categoryKey: 'personal_$category',
                title: budgetCategoryDisplayName(category),
                total: _categorySubtotal(
                  subtotal,
                  currency,
                  missing: unavailable,
                  count: entries.length,
                  estimated: estimated,
                ),
                unconvertedCount: unavailable,
                initiallyExpanded: i == 0,
                children: [
                  for (final entry in entries)
                    _myExpenseRow(entry, members, currency, solo: solo),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget _reservationGroup(
    BudgetExpenseGroup<QueryDocumentSnapshot<Map<String, dynamic>>> group,
    String title,
    TripReservation? booking,
    List<TripMember> members,
  ) {
    final totals = reservationExpenseTotals(
      group.items.map((e) => e.data()),
      group.reservationId!,
    );
    final amount = _groupAmount(group);
    final converted = totals.keys.any((currency) => currency != _currency);
    final original = totals.entries
        .map((e) => formatTripMoney(e.value, e.key))
        .join(' + ');
    final amountLabel = amount == null
        ? original
        : '${converted ? '≈ ' : ''}${formatTripMoney(amount, _currency)}';
    final hasUnpaid = group.items.any(
      (e) => (expensePayment(e.data(), members)?.unpaidCount ?? 0) > 0,
    );
    return Container(
      key: ValueKey('budget_reservation_${group.reservationId}'),
      margin: const EdgeInsets.only(bottom: 7),
      decoration: TripUiStyle.card(radius: 11),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('budget_group_${group.reservationId}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.fromLTRB(9, 3, 9, 8),
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: teal,
        collapsedIconColor: muted,
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: darkTeal,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            if (hasUnpaid)
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _profileStream,
                builder: (context, snapshot) =>
                    notificationEnabled(snapshot.data?.data())
                    ? Padding(
                        padding: const EdgeInsets.only(left: 5, right: 6),
                        child: Tooltip(
                          message: 'Unpaid shares',
                          child: Icon(
                            Icons.circle,
                            size: 8,
                            color: Colors.red.shade600,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                amountLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        children: [
          if (converted && amount != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Original: $original',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ),
          for (final expense in group.items) _expenseRow(expense, members),
        ],
      ),
    );
  }

  Widget _budgetViewPicker({bool sharedAvailable = true}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: SegmentedButton<bool>(
      segments: [
        const ButtonSegment(value: true, label: Text('My budget')),
        ButtonSegment(
          value: false,
          label: const Text('Trip budget'),
          enabled: sharedAvailable,
        ),
      ],
      selected: {_showMyBudget || !sharedAvailable},
      showSelectedIcon: false,
      onSelectionChanged: (selected) => setState(() {
        _showMyBudget = selected.single;
        _showBreakdown = false;
        _cityFilter = null;
      }),
    ),
  );

  Widget _breakdownToggle() => Container(
    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    decoration: TripUiStyle.card(radius: 14),
    child: ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      title: const Text(
        'Spending breakdown',
        style: TextStyle(
          color: darkTeal,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      trailing: Icon(
        _showBreakdown
            ? Icons.keyboard_arrow_up_rounded
            : Icons.keyboard_arrow_down_rounded,
        color: muted,
        size: 20,
      ),
      onTap: () => setState(() {
        _showBreakdown = !_showBreakdown;
        if (!_showBreakdown) _cityFilter = null;
      }),
    ),
  );

  Widget _categoryBreakdown(
    Map<String, double> categories,
    double spent,
    String currency,
  ) => Container(
    padding: const EdgeInsets.all(16),
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Spending by category',
          style: TextStyle(
            color: darkTeal,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        if (spent > 0 && categories.isNotEmpty)
          Center(
            child: SizedBox(
              width: 140,
              height: 140,
              child: CustomPaint(painter: _BudgetCategoryChart(categories)),
            ),
          ),
        const SizedBox(height: 14),
        for (final entry in categories.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: Text(entry.key)),
                    Text(formatTripMoney(entry.value, currency)),
                  ],
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: spent > 0 ? (entry.value / spent).clamp(0.0, 1.0) : 0,
                  color: _categoryColor(entry.key),
                  minHeight: 5,
                  backgroundColor: const Color(0xFFE6EFF3),
                ),
              ],
            ),
          ),
        if (categories.isEmpty)
          const Text(
            'No convertible expenses yet.',
            style: TextStyle(color: muted),
          ),
      ],
    ),
  );

  Future<void> _editPersonalTarget(
    double current,
    String currency,
    PersonalTripBudget legacy,
  ) async {
    if (_savingPersonalTarget) return;
    final key = GlobalKey<FormState>();
    var input = current > 0 ? current.toStringAsFixed(2) : '';
    double? amount() => double.tryParse(input.trim().replaceAll(',', '.'));
    final result = await showDialog<double>(
      context: context,
      builder: (dialog) => WaypointActionDialog(
        title: 'My budget',
        description: 'Only you can see this limit. Enter 0 to remove it.',
        icon: Icons.savings_outlined,
        primaryLabel: 'Save',
        onConfirm: () {
          if (key.currentState?.validate() == true) {
            Navigator.pop(dialog, amount());
          }
        },
        children: [
          Form(
            key: key,
            child: TextFormField(
              initialValue: input,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: 'Budget ($currency)'),
              onChanged: (value) => input = value,
              validator: (_) {
                final value = amount();
                return value == null ||
                        !value.isFinite ||
                        value < 0 ||
                        value > 1000000000
                    ? 'Enter a valid budget.'
                    : null;
              },
            ),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _savingPersonalTarget = true);
    try {
      await _personalBudgetService.save(
        widget.trip.id,
        amount: result,
        currency: currency,
        legacy: legacy,
      );
      if (!mounted) return;
      setState(() => _personalCurrency = currency);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Personal budget saved.')));
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save your personal budget (${error.code}).'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your personal budget.')),
      );
    } finally {
      if (mounted) setState(() => _savingPersonalTarget = false);
    }
  }

  Widget _myBudget(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
    List<TripMember> members, {
    bool sharedAvailable = true,
    bool solo = false,
    Map<String, dynamic> groupSettings = const {},
    Map<String, TripReservation> reservations = const {},
    Map<String, ItineraryActivity> activities = const {},
    bool cityAvailable = false,
    bool cityLinksFailed = false,
  }) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final memberId = canonicalTripMemberId(members, uid);
    final shared = personalBudgetSpending(
      expenses,
      dataFor: (expense) => expense.data(),
      members: members,
      memberId: memberId,
    );
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, profileSnapshot) =>
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _personalTargetStream,
            builder: (context, snapshot) =>
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _privateExpenses,
                  builder: (context, privateSnapshot) {
                    final privateRows = privateBudgetEntries(
                      privateSnapshot.data?.docs ??
                          <QueryDocumentSnapshot<Map<String, dynamic>>>[],
                      dataFor: (expense) => expense.data(),
                    );
                    final entries = [...privateRows, ...shared.entries];
                    final legacy = PersonalTripBudget.fromProfile(
                      profileSnapshot.data?.data(),
                      widget.trip.id,
                    );
                    final settings = snapshot.data?.exists == true
                        ? PersonalTripBudget.fromRecord(snapshot.data?.data())
                        : legacy;
                    final currency =
                        _personalCurrency ?? settings.currency ?? _currency;
                    final target =
                        settings.targets.containsKey(currency) || !solo
                        ? settings.target(currency)
                        : _budget(groupSettings, currency: currency);
                    var spent = 0.0;
                    final categories = <String, double>{};
                    var unavailable = 0;
                    for (final entry in entries) {
                      final value = _rates.convert(
                        entry.share.amount,
                        entry.share.currency,
                        currency,
                      );
                      if (value == null) {
                        unavailable++;
                        continue;
                      }
                      spent += value;
                      final category =
                          entry.item.data()['category'] as String? ?? 'Other';
                      categories.update(
                        category,
                        (previous) => previous + value,
                        ifAbsent: () => value,
                      );
                    }
                    final schedule = widget.trip.citySchedule;
                    Map<String, dynamic> allocatedData(
                      PersonalBudgetEntry<
                        QueryDocumentSnapshot<Map<String, dynamic>>
                      >
                      entry,
                    ) => {
                      ...entry.item.data(),
                      'amount': entry.share.amount,
                      'currency': entry.share.currency,
                    };
                    final citySpending =
                        !solo ||
                            schedule == null ||
                            schedule.destinations.length < 2
                        ? null
                        : BudgetCitySpending.calculate(
                            schedule: schedule,
                            start: widget.trip.startDate,
                            expenses: entries.map(allocatedData),
                            reservations: reservations,
                            activities: activities,
                            convert: (data) => _rates.convert(
                              tripExpenseAmount(data),
                              tripExpenseCurrency(data),
                              currency,
                            ),
                          );
                    final filter =
                        solo &&
                            _showBreakdown &&
                            cityAvailable &&
                            citySpending != null &&
                            citySpending.rows.any(
                              (row) => row.key == _cityFilter,
                            )
                        ? _cityFilter
                        : null;
                    final rows =
                        entries
                            .where(
                              (entry) =>
                                  filter == null ||
                                  citySpending!.bucketFor(
                                        allocatedData(entry),
                                      ) ==
                                      filter,
                            )
                            .toList()
                          ..sort(
                            (a, b) =>
                                _expenseDate(b.item.data())
                                    .compareTo(_expenseDate(a.item.data())),
                          );
                    final canEditTarget =
                        uid != null &&
                        _currentTrip.canEdit &&
                        !_savingPersonalTarget;
                    return Stack(
                      children: [
                        ListView(
                          key: const PageStorageKey('personal-budget'),
                          padding: const EdgeInsets.only(bottom: 115),
                          children: [
                            if (!solo)
                              _budgetViewPicker(
                                sharedAvailable: sharedAvailable,
                              )
                            else
                              const SizedBox(height: 12),
                            BudgetSummaryPanel(
                              spent: spent,
                              target: target,
                              currency: currency,
                              isPersonal: true,
                              onCurrencyTap: () async {
                                final chosen = await showTripCurrencyPicker(
                                  context,
                                  currency,
                                );
                                if (chosen != null && mounted) {
                                  setState(() => _personalCurrency = chosen);
                                }
                              },
                              onEditTarget: canEditTarget
                                  ? () => _editPersonalTarget(
                                      target,
                                      currency,
                                      legacy,
                                    )
                                  : null,
                            ),
                            if (snapshot.hasError)
                              const Padding(
                                padding: EdgeInsets.fromLTRB(20, 7, 20, 0),
                                child: Text(
                                  'Personal budget could not be loaded. Check your connection.',
                                  style: TextStyle(color: muted, fontSize: 11),
                                ),
                              ),
                            if (!solo)
                              const Padding(
                                padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                                child: Text(
                                  'Your personal expenses and limit are private.',
                                  style: TextStyle(color: muted, fontSize: 11),
                                ),
                              ),
                            if (solo) ...[
                              _breakdownToggle(),
                              if (_showBreakdown) ...[
                                _categoryBreakdown(categories, spent, currency),
                                if (citySpending != null)
                                  _citySpending(
                                    citySpending,
                                    cityAvailable,
                                    cityLinksFailed,
                                    currency: currency,
                                  ),
                              ],
                            ],
                            if (!sharedAvailable)
                              const Padding(
                                padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                                child: Text(
                                  'Shared expenses are not available to you. Only your private purchases are included.',
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                              ),
                            if (privateSnapshot.hasError)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text(
                                  'Personal expenses could not be loaded.',
                                  style: TextStyle(color: muted),
                                ),
                              )
                            else if (!privateSnapshot.hasData)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                            if (unavailable > 0 || shared.unresolvedCount > 0)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  12,
                                  20,
                                  0,
                                ),
                                child: Text(
                                  [
                                    if (unavailable > 0)
                                      '$unavailable of your expenses have no exchange rate and are excluded from the total.',
                                    if (shared.unresolvedCount > 0)
                                      '${shared.unresolvedCount} trip expenses have incomplete split details and cannot be allocated.',
                                  ].join(' '),
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 11,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            if (unavailable > 0 && !_loadingRates)
                              TextButton(
                                onPressed: () {
                                  setState(() => _loadingRates = true);
                                  _loadRates();
                                },
                                child: const Text('Retry exchange rates'),
                              ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                23,
                                20,
                                12,
                              ),
                              child: Text(
                                solo ? 'Expenses' : 'My expenses',
                                style: const TextStyle(
                                  color: darkTeal,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                            ),
                            if (filter != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${rows.length} matching expenses',
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          setState(() => _cityFilter = null),
                                      child: const Text('Clear'),
                                    ),
                                  ],
                                ),
                              ),
                            if (rows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    filter != null
                                        ? 'No expenses match this city.'
                                        : 'No expenses yet.',
                                  ),
                                ),
                              )
                            else
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: _personalCategories(
                                  rows,
                                  members,
                                  currency,
                                  solo: solo,
                                ),
                              ),
                          ],
                        ),
                        if (uid != null && _currentTrip.canEdit)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                19,
                              ),
                              child: Row(
                                children: [
                                  if (!solo &&
                                      sharedAvailable &&
                                      _currentTrip.canEditExpenses) ...[
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _addExpense(
                                          currency: currency,
                                          personal: false,
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(0, 53),
                                          foregroundColor: teal,
                                          backgroundColor: Colors.white,
                                          side: const BorderSide(color: teal),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.group_add_outlined,
                                          size: 19,
                                        ),
                                        label: const Text(
                                          'Shared cost',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => _addExpense(
                                        currency: currency,
                                        personal: true,
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: teal,
                                        minimumSize: const Size(0, 53),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                        ),
                                      ),
                                      icon: const Icon(Icons.add, size: 19),
                                      label: Text(
                                        solo ? 'Add expense' : 'Personal cost',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
          ),
    );
  }

  Widget _expenseDetailLine(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(color: muted, fontSize: 11),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: darkTeal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _myExpenseRow(
    PersonalBudgetEntry<QueryDocumentSnapshot<Map<String, dynamic>>> entry,
    List<TripMember> members,
    String currency, {
    bool solo = false,
  }) {
    final data = entry.item.data();
    final share = entry.share;
    final isPrivate = PersonalExpenseService.isPrivateReference(
      entry.item.reference,
    );
    final converted = _rates.convert(share.amount, share.currency, currency);
    final amountText = formatTripMoney(share.amount, share.currency);
    final payment = isPrivate ? null : expensePayment(data, members);
    final memberId = canonicalTripMemberId(
      members,
      FirebaseAuth.instance.currentUser?.uid,
    );
    final paymentStatus = payment == null || memberId == null
        ? ''
        : payment.isPaid(memberId)
        ? 'Paid'
        : 'Unpaid';
    final date = data['date'];
    final dateLabel = date is Timestamp
        ? MaterialLocalizations.of(context).formatMediumDate(date.toDate())
        : '';
    final canEdit =
        _currentTrip.canEdit && (isPrivate || _currentTrip.canEditExpenses);
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: TripUiStyle.card(radius: 11),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('personal_expense_${entry.item.reference.path}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.fromLTRB(12, 2, 12, 9),
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: teal,
        collapsedIconColor: muted,
        title: Row(
          children: [
            Expanded(
              child: Text(
                data['title'] as String? ?? 'Expense',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                amountText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        children: [
          const Divider(height: 1, color: TripUiStyle.border),
          const SizedBox(height: 5),
          _expenseDetailLine(
            'Category',
            data['category'] as String? ?? 'Other',
          ),
          _expenseDetailLine('Type', isPrivate ? 'Personal' : 'Shared'),
          _expenseDetailLine('Date', dateLabel),
          if (payment != null)
            _expenseDetailLine('Split', '${payment.peopleCount} people'),
          if (paymentStatus.isNotEmpty)
            _expenseDetailLine('My payment', paymentStatus),
          if (!isPrivate)
            _expenseDetailLine(
              'Original total',
              formatTripMoney(
                tripExpenseAmount(data),
                tripExpenseCurrency(data),
              ),
            ),
          if (share.currency != currency && converted != null)
            _expenseDetailLine(
              'Converted share',
              '≈ ${formatTripMoney(converted, currency)}',
            ),
          Row(
            children: [
              if (!isPrivate && !solo)
                TextButton(
                  onPressed: () => _showPayments(entry.item, members),
                  child: const Text(
                    'Payment status',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              const Spacer(),
              if (canEdit)
                TextButton(
                  onPressed: () => _openExpense(entry.item),
                  child: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
              if (canEdit)
                TextButton(
                  onPressed: () => _deleteExpense(entry.item),
                  style: TextButton.styleFrom(
                    foregroundColor: TripUiStyle.danger,
                  ),
                  child: const Text('Delete', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _citySpending(
    BudgetCitySpending breakdown,
    bool available,
    bool linksFailed, {
    String? currency,
  }) {
    final code = currency ?? _currency;
    final rows = breakdown.rows;
    final total = rows.fold<double>(
      0,
      (subtotal, row) => subtotal + row.amount,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Spending by city',
                  style: TextStyle(
                    color: darkTeal,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_cityFilter != null)
                TextButton(
                  onPressed: () => setState(() => _cityFilter = null),
                  child: const Text('Show all'),
                ),
            ],
          ),
          if (!available)
            Text(
              linksFailed
                  ? 'City breakdown unavailable. Trip totals are still shown above.'
                  : 'Loading trip links…',
              style: const TextStyle(color: muted, fontSize: 12),
            )
          else ...[
            const Text(
              'Tap a city to filter expenses',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Material(
                  color: _cityFilter == row.key
                      ? const Color(0xFFD7EDF1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(
                      () =>
                          _cityFilter = _cityFilter == row.key ? null : row.key,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                row.key == BudgetCitySpending.transferKey
                                    ? Icons.train_outlined
                                    : row.key ==
                                          BudgetCitySpending.unassignedKey
                                    ? Icons.receipt_long_outlined
                                    : Icons.location_on_outlined,
                                color: teal,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      row.label,
                                      style: const TextStyle(
                                        color: darkTeal,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      row.dayCount == null
                                          ? '${row.expenseCount} expenses'
                                          : '${row.dayCount} ${row.dayCount == 1 ? 'day' : 'days'} · ${row.expenseCount} expenses',
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      formatTripMoney(row.amount, code),
                                      textAlign: TextAlign.end,
                                      style: const TextStyle(
                                        color: darkTeal,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (row.dayCount != null)
                                      Text(
                                        '${formatTripMoney(row.amount / row.dayCount!, code)}/day',
                                        textAlign: TextAlign.end,
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    if (row.missingRates > 0)
                                      Text(
                                        '${row.missingRates} unconverted',
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: total > 0
                                ? (row.amount / total).clamp(0.0, 1.0)
                                : 0,
                            minHeight: 5,
                            color: teal,
                            backgroundColor: const Color(0xFFE6EFF3),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const Divider(),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total spent',
                    style: TextStyle(
                      color: darkTeal,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  formatTripMoney(total, code),
                  style: const TextStyle(
                    color: teal,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Linked bookings and activities use their scheduled dates; other expenses use their recorded dates. Transfers are separate.',
              style: TextStyle(color: muted, fontSize: 11, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  Widget _personalBalances(
    Map<String, Map<String, double>> balances,
    List<TripMember> members,
    Map<String, dynamic> tripData,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
  ) {
    // Do not add balances in different currencies together.
    final openCount = balances.values.fold<int>(
      0,
      (total, amounts) => total + amounts.length,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      decoration: TripUiStyle.card(radius: 14),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const PageStorageKey('budget_balances'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: teal,
        collapsedIconColor: muted,
        title: Row(
          children: [
            const Expanded(
              child: Text(
                'Balances',
                style: TextStyle(
                  color: darkTeal,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              openCount == 0 ? 'All settled' : '$openCount outstanding',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
        ),
        children: [
          const Divider(height: 1, color: TripUiStyle.border),
          if (balances.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 11),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'No outstanding payments',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ),
          for (final member in members)
            if (balances.containsKey(member.id))
              for (final entry in balances[member.id]!.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              member.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: darkTeal,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              entry.value > 0 ? 'Owes you' : 'You owe',
                              style: const TextStyle(
                                color: muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        formatTripMoney(entry.value.abs(), entry.key),
                        style: TextStyle(
                          color: entry.value > 0
                              ? teal
                              : const Color(0xFFB66A2A),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _groupBalances(tripData, expenses),
              style: TextButton.styleFrom(
                foregroundColor: teal,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text(
                'View group balances',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expenseRow(
    QueryDocumentSnapshot<Map<String, dynamic>> expense,
    List<TripMember> members,
  ) {
    final data = expense.data();
    final date = data['date'];
    final dateText = date is Timestamp
        ? MaterialLocalizations.of(context).formatMediumDate(date.toDate())
        : '';
    var payer = data['paidByName'] as String?;
    final payerId =
        data['paidByMemberId'] as String? ?? data['paidByUid'] as String?;
    for (final member in members) {
      if (member.matchesId(payerId)) {
        payer = member.labelFor(FirebaseAuth.instance.currentUser?.uid);
        break;
      }
    }
    final category = data['category'] as String? ?? 'Other';
    final converted = tripExpenseCurrency(data) == _currency
        ? null
        : _converted(data);
    final payment = expensePayment(data, members);
    final status = payment == null
        ? 'Split details unavailable'
        : payment.unpaidCount > 0
        ? '${payment.unpaidCount} unpaid'
        : payment.unassignedCount > 0
        ? 'Listed shares settled'
        : 'Settled';

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: TripUiStyle.card(radius: 11),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('trip_expense_${expense.id}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.fromLTRB(12, 2, 12, 9),
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: teal,
        collapsedIconColor: muted,
        title: Row(
          children: [
            Expanded(
              child: Text(
                data['title'] as String? ?? 'Expense',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (payment != null && payment.unpaidCount > 0)
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _profileStream,
                builder: (context, snapshot) {
                  if (!notificationEnabled(snapshot.data?.data())) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Tooltip(
                      message: 'Unpaid shares',
                      child: Semantics(
                        label: 'Unpaid shares',
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: Colors.red.shade600,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                formatTripMoney(
                  tripExpenseAmount(data),
                  tripExpenseCurrency(data),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        children: [
          const Divider(height: 1, color: TripUiStyle.border),
          const SizedBox(height: 5),
          _expenseDetailLine('Date', dateText),
          _expenseDetailLine('Category', category),
          if (payer != null && payer.isNotEmpty)
            _expenseDetailLine('Paid by', payer),
          if (payment != null)
            _expenseDetailLine('Split', '${payment.peopleCount} people'),
          _expenseDetailLine('Payment', status),
          if (payment != null && payment.unassignedCount > 0)
            _expenseDetailLine(
              'Unassigned',
              '${payment.unassignedCount} shares · '
                  '${formatTripMoney(payment.unassignedAmount, payment.currency)}',
            ),
          if (converted != null)
            _expenseDetailLine(
              'Converted',
              '≈ ${formatTripMoney(converted, _currency)}',
            ),
          Row(
            children: [
              TextButton(
                onPressed: () => _showPayments(expense, members),
                child: const Text('Payments', style: TextStyle(fontSize: 12)),
              ),
              const Spacer(),
              if (_currentTrip.canEditExpenses) ...[
                TextButton(
                  onPressed: () => _openExpense(expense),
                  child: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
                TextButton(
                  onPressed: () => _deleteExpense(expense),
                  style: TextButton.styleFrom(
                    foregroundColor: TripUiStyle.danger,
                  ),
                  child: const Text('Delete', style: TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _tripStream,
      builder: (context, tripSnapshot) {
        if (tripSnapshot.hasError) {
          return const Center(child: Text('Could not load trip budget.'));
        }

        if (!tripSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final visibleTrip = tripSnapshot.data?.data();
        if (visibleTrip == null) {
          return const Center(child: Text('Trip unavailable.'));
        }
        final liveTrip = Trip.fromMap(widget.trip.id, visibleTrip);
        _liveTrip = liveTrip;
        if (!liveTrip.canReadExpenses) {
          return _myBudget(
            [],
            _membersService.fromTripData(visibleTrip),
            sharedAvailable: false,
          );
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _expenseStream,
          builder: (context, expenseSnapshot) {
            if (expenseSnapshot.hasError) {
              return const Center(
                child: Text(
                  'Could not load expenses. Check Firestore permissions.',
                  textAlign: TextAlign.center,
                ),
              );
            }
            if (!tripSnapshot.hasData || !expenseSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final tripData = tripSnapshot.data!.data();
            if (tripData == null ||
                !Trip.fromMap(widget.trip.id, tripData).canReadExpenses) {
              return const Center(
                child: Text('Expenses are private to the trip owner.'),
              );
            }
            final roster = _membersService.fromTripData(tripData);
            final activeMembers = roster
                .where((member) => member.isActive)
                .toList();
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _settingsStream,
              builder: (context, settingsSnapshot) {
                final settingsUnavailable = settingsSnapshot.hasError;
                if (!settingsSnapshot.hasData && !settingsUnavailable) {
                  return const Center(child: CircularProgressIndicator());
                }
                final settings = _budgetSettings.merged(
                  tripData,
                  settingsUnavailable ? null : settingsSnapshot.data?.data(),
                );
                final saved = settings['budgetCurrency'];
                if (saved is String &&
                    saved.isNotEmpty &&
                    saved != _lastSavedCurrency) {
                  // The private settings may arrive after a cached empty snapshot.
                  // Do not leave the budget showing a different currency by default.
                  if (!_currencyChosenLocally) {
                    _currency = saved;
                  }
                  _lastSavedCurrency = saved;
                }

                return StreamBuilder<List<TripReservation>>(
                  stream: _reservations,
                  builder: (context, reservationSnapshot) =>
                      StreamBuilder<List<ItineraryActivity>>(
                        stream: _activities,
                        builder: (context, activitySnapshot) {
                          final reservations = {
                            for (final booking
                                in reservationSnapshot.data ??
                                    <TripReservation>[])
                              booking.id: booking,
                          };
                          final activities = {
                            for (final activity
                                in activitySnapshot.data ??
                                    <ItineraryActivity>[])
                              activity.id: activity,
                          };
                          final expenses = expenseSnapshot.data!.docs;
                          final solo = usesSingleBudget(
                            travelers: Trip.fromMap(
                              widget.trip.id,
                              tripData,
                            ).effectiveTravelers,
                            rosterSize: roster.length,
                          );
                          final cityAvailable =
                              reservationSnapshot.hasData &&
                              !reservationSnapshot.hasError &&
                              activitySnapshot.hasData &&
                              !activitySnapshot.hasError;
                          if (_showMyBudget || solo) {
                            return _myBudget(
                              expenses,
                              roster,
                              solo: solo,
                              groupSettings: settings,
                              reservations: reservations,
                              activities: activities,
                              cityAvailable: cityAvailable,
                              cityLinksFailed:
                                  reservationSnapshot.hasError ||
                                  activitySnapshot.hasError,
                            );
                          }
                          final schedule = widget.trip.citySchedule;
                          final citySpending =
                              schedule == null ||
                                  schedule.destinations.length < 2
                              ? null
                              : BudgetCitySpending.calculate(
                                  schedule: schedule,
                                  start: widget.trip.startDate,
                                  expenses: expenses.map((e) => e.data()),
                                  reservations: reservations,
                                  activities: activities,
                                  convert: _converted,
                                );
                          final activeCityFilter =
                              cityAvailable &&
                                  citySpending != null &&
                                  citySpending.rows.any(
                                    (row) => row.key == _cityFilter,
                                  )
                              ? _cityFilter
                              : null;
                          final budget = _budget(settings);
                          final personalBalances = personalExpenseBalances(
                            expenses.map((e) => e.data()),
                            roster,
                            FirebaseAuth.instance.currentUser?.uid,
                          );
                          final attention = expenses
                              .where(
                                (expense) => needsPaymentAttention(
                                  expense.data(),
                                  roster,
                                  FirebaseAuth.instance.currentUser?.uid,
                                  canConfirm: _currentTrip.canEditExpenses,
                                ),
                              )
                              .toList();
                          final due = unpaidExpenseTotals(
                            expenses.map((expense) => expense.data()),
                            roster,
                            FirebaseAuth.instance.currentUser?.uid,
                          );
                          var spent = 0.0;
                          var missingRates = 0;
                          final byCategory = <String, double>{};
                          for (final expense in expenses) {
                            final data = expense.data();
                            final amount = _converted(data);
                            if (amount == null) {
                              missingRates++;
                              continue;
                            }
                            spent += amount;
                            final category =
                                data['category'] as String? ?? 'Other';
                            byCategory.update(
                              category,
                              (existing) => existing + amount,
                              ifAbsent: () => amount,
                            );
                          }

                          final ordered =
                              expenses
                                  .where(
                                    (expense) =>
                                        _matchesFilters(
                                          expense.data(),
                                          roster,
                                        ) &&
                                        (activeCityFilter == null ||
                                            citySpending!.bucketFor(
                                                  expense.data(),
                                                ) ==
                                                activeCityFilter),
                                  )
                                  .toList()
                                ..sort(
                                  (a, b) =>
                                      _compareExpenses(a.data(), b.data()),
                                );

                          return Stack(
                            children: [
                              ListView(
                                padding: const EdgeInsets.only(bottom: 115),
                                children: [
                                  _budgetViewPicker(),
                                  BudgetSummaryPanel(
                                    spent: spent,
                                    target: budget,
                                    currency: _currency,
                                    onCurrencyTap: () async {
                                      final code = await showTripCurrencyPicker(
                                        context,
                                        _currency,
                                      );
                                      if (code != null && mounted) {
                                        await _changeCurrency(code);
                                      }
                                    },
                                    onEditTarget: _currentTrip.canEditExpenses
                                        ? () => _editBudget(budget)
                                        : null,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      5,
                                      20,
                                      0,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        onPressed: () => showTripMembersSheet(
                                          context,
                                          widget.trip,
                                        ),
                                        style: TextButton.styleFrom(
                                          foregroundColor: teal,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        icon: const Icon(
                                          Icons.people_outline,
                                          size: 16,
                                        ),
                                        label: Text(
                                          'Tripmates (${activeMembers.length})',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ),
                                  // Only show actionable warnings when a currency cannot be
                                  // converted. Routine rate-provider explanations stay hidden.
                                  if (missingRates > 0)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        18,
                                        8,
                                        18,
                                        0,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.info_outline,
                                            color: muted,
                                            size: 15,
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              '$missingRates expense(s) excluded: exchange rate unavailable.',
                                              style: const TextStyle(
                                                color: muted,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                          if (!_loadingRates)
                                            TextButton(
                                              onPressed: () {
                                                setState(
                                                  () => _loadingRates = true,
                                                );
                                                _loadRates();
                                              },
                                              child: const Text('Retry'),
                                            ),
                                        ],
                                      ),
                                    ),
                                  if (settingsUnavailable)
                                    const Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        18,
                                        12,
                                        18,
                                        0,
                                      ),
                                      child: Text(
                                        'Shared expenses are available. Budget targets could not be loaded; check the published Firestore rules.',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  if (attention.isNotEmpty)
                                    StreamBuilder<
                                      DocumentSnapshot<Map<String, dynamic>>
                                    >(
                                      stream: _profileStream,
                                      builder: (context, snapshot) {
                                        if (!notificationEnabled(
                                          snapshot.data?.data(),
                                        )) {
                                          return const SizedBox.shrink();
                                        }
                                        return Card(
                                          margin: const EdgeInsets.fromLTRB(
                                            16,
                                            12,
                                            16,
                                            0,
                                          ),
                                          child: ListTile(
                                            leading: const Icon(
                                              Icons
                                                  .notifications_active_outlined,
                                              color: Colors.deepOrange,
                                            ),
                                            title: const Text(
                                              'Payment reminder',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            subtitle: Text(
                                              due.isEmpty
                                                  ? 'Payments are awaiting your confirmation.'
                                                  : 'Outstanding: ${due.entries.map((entry) => formatTripMoney(entry.value, entry.key)).join(' · ')}',
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                            trailing: const Icon(
                                              Icons.chevron_right_rounded,
                                            ),
                                            onTap: () => _showOutstanding(
                                              attention,
                                              roster,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  if (roster.length > 1)
                                    _personalBalances(
                                      personalBalances,
                                      roster,
                                      tripData,
                                      expenses,
                                    ),
                                  _breakdownToggle(),
                                  if (_showBreakdown) ...[
                                    _categoryBreakdown(
                                      byCategory,
                                      spent,
                                      _currency,
                                    ),
                                    if (citySpending != null)
                                      _citySpending(
                                        citySpending,
                                        cityAvailable,
                                        reservationSnapshot.hasError ||
                                            activitySnapshot.hasError,
                                      ),
                                  ],
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      23,
                                      20,
                                      17,
                                    ),
                                    child: Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Shared expenses',
                                            style: TextStyle(
                                              color: darkTeal,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Filter expenses',
                                          onPressed: () =>
                                              _openFilters(expenses, roster),
                                          icon: Icon(
                                            _hasFilters
                                                ? Icons.filter_alt
                                                : Icons.filter_alt_outlined,
                                            color: teal,
                                          ),
                                        ),
                                        DropdownButton<_ExpenseSort>(
                                          value: _sort,
                                          underline: const SizedBox.shrink(),
                                          style: const TextStyle(
                                            color: darkTeal,
                                            fontSize: 12,
                                          ),
                                          items: const [
                                            DropdownMenuItem(
                                              value: _ExpenseSort.newest,
                                              child: Text('Date: newest'),
                                            ),
                                            DropdownMenuItem(
                                              value: _ExpenseSort.oldest,
                                              child: Text('Date: oldest'),
                                            ),
                                            DropdownMenuItem(
                                              value: _ExpenseSort.lowest,
                                              child: Text('Amount: lowest'),
                                            ),
                                            DropdownMenuItem(
                                              value: _ExpenseSort.highest,
                                              child: Text('Amount: highest'),
                                            ),
                                            DropdownMenuItem(
                                              value: _ExpenseSort.category,
                                              child: Text('Category'),
                                            ),
                                          ],
                                          onChanged: (value) {
                                            if (value != null) {
                                              setState(() => _sort = value);
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_hasFilters)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        0,
                                        20,
                                        8,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${ordered.length} matching expenses · Trip totals are unchanged',
                                              style: const TextStyle(
                                                color: muted,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () => setState(() {
                                              _categoryFilter = null;
                                              _payerFilter = null;
                                              _dateFilter = null;
                                              _cityFilter = null;
                                            }),
                                            child: const Text('Clear'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (ordered.isEmpty && _hasFilters)
                                    const Padding(
                                      padding: EdgeInsets.all(24),
                                      child: Center(
                                        child: Text(
                                          'No expenses match your filters.',
                                        ),
                                      ),
                                    )
                                  else if (ordered.isEmpty)
                                    const Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        22,
                                        42,
                                        22,
                                        20,
                                      ),
                                      child: Column(
                                        children: [
                                          Icon(
                                            Icons.receipt_long_outlined,
                                            color: teal,
                                            size: 42,
                                          ),
                                          SizedBox(height: 12),
                                          Text(
                                            'No expenses yet',
                                            style: TextStyle(
                                              color: darkTeal,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          SizedBox(height: 8),
                                          Text(
                                            'Add expenses from Budget or your itinerary.',
                                            style: TextStyle(color: muted),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                      child: _groupedExpenses(
                                        ordered,
                                        roster,
                                        reservations,
                                        reservationSnapshot.hasError,
                                      ),
                                    ),
                                ],
                              ),
                              if (_currentTrip.canEditExpenses)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      19,
                                    ),
                                    child: FilledButton.icon(
                                      onPressed: () => _addExpense(),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 53),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 23,
                                        ),
                                        backgroundColor: teal,
                                      ),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Add shared expense'),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                );
              },
            );
          },
        );
      },
    );
  }
}

Color _categoryColor(String category) => switch (category) {
  'Transport' => const Color(0xFF087E8B),
  'Stay' => const Color(0xFF648EB1),
  'Food' => const Color(0xFFE5A05D),
  'Activities' => const Color(0xFF8A78B8),
  'Sightseeing' => const Color(0xFF6AA77C),
  'Shopping' => const Color(0xFFCC7897),
  _ => const Color(0xFF8798A4),
};

class _BudgetCategoryChart extends CustomPainter {
  _BudgetCategoryChart(this.categories);

  final Map<String, double> categories;

  @override
  void paint(Canvas canvas, Size size) {
    final total = categories.values
        .where((value) => value > 0)
        .fold(0.0, (a, b) => a + b);
    if (total <= 0) return;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: math.min(size.width, size.height) / 2 - 14,
    );
    var start = -math.pi / 2;
    for (final entry in categories.entries) {
      if (entry.value <= 0) continue;
      final sweep = entry.value / total * 2 * math.pi;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = _categoryColor(entry.key)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _BudgetCategoryChart oldDelegate) => true;
}
