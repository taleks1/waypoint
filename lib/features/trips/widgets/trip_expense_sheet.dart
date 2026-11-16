import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/trip.dart';
import '../models/personal_trip_budget.dart';
import '../models/trip_reservation.dart';
import '../services/trip_members_service.dart';
import '../services/trip_expense_payment_service.dart';
import '../services/trip_budget_settings_service.dart';
import '../services/personal_expense_service.dart';
import 'trip_members_sheet.dart';
import 'trip_currency_picker.dart';
import 'expense_editor_frame.dart';

double tripExpenseAmount(Map<String, dynamic> data) =>
    (data['amount'] as num?)?.toDouble() ??
    (data['amountEUR'] as num?)?.toDouble() ??
    0;

String tripExpenseCurrency(Map<String, dynamic> data) =>
    data['currency'] as String? ?? 'EUR';

/// Match both current reservation links and older itinerary-linked expenses.
bool isReservationExpense(Map<String, dynamic> data, String reservationId) =>
    data['reservationId'] == reservationId ||
    data['activityId'] == 'reservation_$reservationId';

/// Sum each expense once and keep different currencies separate.
Map<String, double> reservationExpenseTotals(
    Iterable<Map<String, dynamic>> expenses, String reservationId) {
  final totals = <String, double>{};
  for (final data in expenses) {
    if (!isReservationExpense(data, reservationId)) continue;
    final currency = tripExpenseCurrency(data);
    final amount = tripExpenseAmount(data);
    if (!amount.isFinite) continue;
    totals.update(currency, (value) => value + amount, ifAbsent: () => amount);
  }
  return totals;
}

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
  TripReservation? reservation,
  String? preferredCurrency,
  bool additionalReservationExpense = false,
  bool personalByDefault = false,
  bool fixedExpenseType = false,
  DocumentSnapshot<Map<String, dynamic>>? expense,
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
          reservation: reservation,
          preferredCurrency: preferredCurrency,
          additionalReservationExpense: additionalReservationExpense,
          personalByDefault: personalByDefault,
          fixedExpenseType: fixedExpenseType,
          expense: expense,
        ),
      ) ??
      false;
}

class TripExpenseSheet extends StatefulWidget {
  const TripExpenseSheet({
    super.key,
    required this.trip,
    this.activity,
    this.reservation,
    this.preferredCurrency,
    this.additionalReservationExpense = false,
    this.personalByDefault = false,
    this.fixedExpenseType = false,
    this.expense,
  });

  final Trip trip;
  final ItineraryActivity? activity;
  final TripReservation? reservation;
  final String? preferredCurrency;
  final bool additionalReservationExpense;
  final bool personalByDefault;
  final bool fixedExpenseType;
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
  // A member can cover named children or partners who have no Waypoint account.
  final Map<String, List<String>> _extraPeople = {};
  late DateTime _date;
  bool _saving = false;
  bool _amountInvalid = false;
  bool _descriptionInvalid = false;
  bool _personal = false;
  bool _canEditShared = false;
  bool _solo = false;
  final _personalExpenses = PersonalExpenseService();
  bool get _linkedBooking => widget.reservation != null || widget.activity?.reservationId != null;

  @override
  void initState() {
    super.initState();
    _personal = widget.expense != null
      ? PersonalExpenseService.isPrivateReference(widget.expense!.reference)
      : !_linkedBooking && (widget.personalByDefault ||
          (!widget.fixedExpenseType && !widget.trip.canEditExpenses));
    if (!_personal && widget.expense == null && !_linkedBooking) {
      _splitMode = 'everyone';
    }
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
    if (widget.activity?.reservationId != null) {
      for (final type in ReservationType.values) {
        if (type.label == widget.activity?.category) {
          _category = type.expenseCategory;
          break;
        }
      }
    }
    final reservation = widget.reservation;
    if (reservation != null) {
      _title.text = widget.additionalReservationExpense ? '' : reservation.title;
      _date = DateUtils.dateOnly(reservation.date);
      _category = reservation.type.expenseCategory;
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

      final savedExtra = existing['splitExtraPeople'];
      if (savedExtra is Map) {
        for (final entry in savedExtra.entries) {
          if (entry.key is String && entry.value is List) {
            _extraPeople[entry.key as String] = (entry.value as List)
                .whereType<String>().where((name) => name.trim().isNotEmpty).toList();
          }
        }
      }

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

  int _peopleCount(Iterable<String> ids, {Map<String, List<String>>? extra}) {
    final names = extra ?? _extraPeople;
    return ids.fold<int>(0, (count, id) => count + 1 + (names[id]?.length ?? 0));
  }

  String _coveredAmountPreview(double? amount, int units, int total) {
    final shares = '$units ${units == 1 ? 'share' : 'shares'}';
    if (amount == null || !amount.isFinite || amount <= 0 || total <= 0) {
      return shares;
    }
    return '$shares · ≈ ${formatTripMoney(amount * units / total, _currency)}';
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
    var preserveEveryone = _preserveSavedEveryone;
    final extra = <String, List<String>>{
      for (final entry in _extraPeople.entries)
        entry.key: List<String>.of(entry.value),
    };

    final result = await showModalBottomSheet<
        ({String mode, Set<String> selected, bool preserveEveryone,
          Map<String, List<String>> extra})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final activeIds = mode == 'everyone'
              ? (preserveEveryone ? selectedIds :
                  members.where((member) => member.isActive)
                      .map((member) => member.id).toSet())
              : mode == 'dont_split' ? {_payerId(members)} : selectedIds;
          final count = mode == 'dont_split' ? 1
              : _peopleCount(activeIds, extra: extra);
          final amount = double.tryParse(
            _amount.text.trim().replaceAll(',', '.'),
          );

          Future<void> addCoveredPerson(String memberId) async {
            var enteredName = '';
            final name = await showDialog<String>(
              context: sheetContext,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Add child or partner'),
                content: TextField(
                  onChanged: (value) => enteredName = value,
                  autofocus: true,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Person name *',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    border: OutlineInputBorder(),
                  ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancel')),
                  FilledButton(
                    onPressed: () {
                      final value = enteredName.trim();
                      if (value.isNotEmpty) Navigator.pop(dialogContext, value);
                    },
                    child: const Text('Add'),
                  ),
                ],
              ),
            );
            if (name == null || !sheetContext.mounted) return;
            setSheetState(() => extra.putIfAbsent(memberId, () => []).add(name));
          }

          return SafeArea(
            top: false,
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.78,
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(18, 10, 18, 8),
                    child: Text('Split between', style: TextStyle(
                      color: darkTeal, fontSize: 21, fontWeight: FontWeight.w800)),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text('Assign children or partners to the person who '
                      'will pay for them. They do not need an account.',
                      style: TextStyle(color: _muted, fontSize: 12)),
                  ),
                  for (final option in const [
                    ('individuals', 'Individuals'),
                    ('everyone', 'Everyone'),
                    ('dont_split', "Don't split"),
                  ])
                    ListTile(
                      dense: true,
                      title: Text(option.$2),
                      trailing: mode == option.$1
                          ? const Icon(Icons.check_rounded, color: teal) : null,
                      onTap: () => setSheetState(() {
                        mode = option.$1;
                        preserveEveryone = false;
                        if (mode == 'individuals' && selectedIds.isEmpty) {
                          selectedIds.add(_payerId(members));
                        }
                      }),
                    ),
                  const Divider(height: 1),
                  Expanded(child: ListView(children: [
                    for (final member in members) ...[
                      CheckboxListTile(
                        key: ValueKey('split-member-${member.id}'),
                        dense: true,
                        value: activeIds.contains(member.id),
                        controlAffinity: ListTileControlAffinity.trailing,
                        title: Text(member.labelFor(_currentUid)),
                        secondary: CircleAvatar(
                          backgroundColor: teal.withValues(alpha: 0.10),
                          child: Text(member.initial, style: const TextStyle(color: teal)),
                        ),
                        activeColor: teal,
                        onChanged: mode != 'individuals' ? null : (value) {
                          setSheetState(() {
                            if (value == true) {
                              selectedIds.add(member.id);
                            } else {
                              selectedIds.remove(member.id);
                            }
                          });
                        },
                      ),
                      if (mode != 'dont_split' && activeIds.contains(member.id))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(72, 0, 14, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _coveredAmountPreview(
                                  amount,
                                  1 + (extra[member.id]?.length ?? 0),
                                  count,
                                ),
                                style: const TextStyle(color: _muted, fontSize: 12),
                              ),
                              for (final name in extra[member.id] ?? const <String>[])
                                Row(children: [
                                  const Icon(Icons.person_outline_rounded,
                                    size: 16, color: teal),
                                  const SizedBox(width: 5),
                                  Expanded(child: Text(name, maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12))),
                                  IconButton(
                                    tooltip: 'Remove $name',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close_rounded, size: 17),
                                    onPressed: () => setSheetState(() =>
                                        extra[member.id]!.remove(name)),
                                  ),
                                ]),
                              TextButton.icon(
                                onPressed: count >= 100 ? null
                                    : () => addCoveredPerson(member.id),
                                icon: const Icon(Icons.person_add_alt_rounded, size: 17),
                                label: const Text('Add child / partner'),
                              ),
                            ],
                          ),
                        ),
                    ],
                    if (widget.trip.isOwner)
                      TextButton.icon(
                        onPressed: () async {
                          Navigator.pop(sheetContext);
                          await showTripMembersSheet(context, widget.trip);
                        },
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Manage tripmates'),
                      ),
                  ])),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 9),
                    child: Row(children: [
                      Expanded(child: Text(
                        count == 0 ? 'Choose at least one person'
                            : amount == null || amount <= 0
                                ? '$count people'
                                : '${formatTripMoney(amount / count, _currency)} per person',
                        style: const TextStyle(
                          color: darkTeal, fontWeight: FontWeight.w700),
                      )),
                      Text('$count people'),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: count == 0 || count > 100 ? null : () {
                          final chosen = Set<String>.of(activeIds);
                          Navigator.pop(sheetContext, (
                            mode: mode,
                            selected: chosen,
                            preserveEveryone: mode == 'everyone',
                            extra: <String, List<String>>{
                              if (mode != 'dont_split')
                                for (final id in chosen)
                                  if (extra[id]?.isNotEmpty == true)
                                    id: List<String>.of(extra[id]!),
                            },
                          ));
                        },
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
        _individualIds..clear()..addAll(result.selected);
        _extraPeople..clear()..addAll(result.extra);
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

    final amountInvalid = amount == null || amount <= 0 || !amount.isFinite;
    if (title.isEmpty || amountInvalid) {
      setState(() {
        _amountInvalid = amountInvalid;
        _descriptionInvalid = title.isEmpty;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an expense and a valid amount.')),
      );
      return;
    }

    if (_personal) {
      setState(() => _saving = true);
      try {
        await _personalExpenses.save(
          tripId: widget.trip.id, title: title, amount: amount, currency: _currency,
          category: _category, note: _note.text.trim(), date: _date,
          existing: widget.expense,
          activityId: widget.activity?.id,
        );
        if (mounted) Navigator.pop(context, true);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save personal expense: $error')));
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }
    if (!_canEditShared) return;
    final selectedIds = _splitIds(members);
    if (selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one person to split.')),
      );
      return;
    }

    final payerId = _payerId(members);
    final payer = members.firstWhere((member) => member.id == payerId);
    final peopleCount = _splitMode == 'dont_split'
        ? 1 : _peopleCount(selectedIds);
    if (peopleCount > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('An expense can include at most 100 people.')));
      return;
    }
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
        'splitCount': peopleCount,
        'splitExtraPeople': {
          if (_splitMode != 'dont_split')
            for (final id in selectedIds)
              if (_extraPeople[id]?.isNotEmpty == true) id: _extraPeople[id]!,
        },
        'date': Timestamp.fromDate(_date),
      };

      if (widget.expense == null) {
        data['activityId'] = widget.activity?.id;
        data['activityTitle'] = widget.activity?.title;
        final reservation = widget.reservation;
        if (reservation != null) {
          data['reservationId'] = reservation.id;
          if (reservation.addToItinerary) {
            data['activityId'] = 'reservation_${reservation.id}';
            data['activityTitle'] = reservation.title;
          }
        } else if (widget.activity?.reservationId != null) {
          data['reservationId'] = widget.activity!.reservationId;
        }
        data['createdAt'] = FieldValue.serverTimestamp();
        data['settledMemberIds'] = <String>[];
        data['paymentReports'] = <String, dynamic>{};

        await FirebaseFirestore.instance
            .collection('trips')
            .doc(widget.trip.id)
            .collection('expenses')
            .add(data);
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
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete expense: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  static const _muted = Color(0xFF527487);
  static const _canvas = Color(0xFFF0F7FA);
  static const _line = Color(0xFFE0EBEF);

  InputDecoration _fieldDecoration(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: const Color(0xFFF7FAFB),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: _line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: _line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: teal, width: 1.5),
    ),
  );

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 10),
        child: Text(title, style: const TextStyle(
          color: darkTeal, fontSize: 16, fontWeight: FontWeight.w800,
        )),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
  );

  Future<void> _pickCurrency() async {
    FocusScope.of(context).unfocus();
    final code = await showTripCurrencyPicker(context, _currency);
    if (code != null && mounted) {
      setState(() => _currency = code);
    }
  }

  Widget _amountCard() => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(
            color: _amountInvalid ? const Color(0xFFD83232) : _line,
            width: _amountInvalid ? 1.8 : 1,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Semantics(
                label: 'Amount',
                child: TextField(
                  key: const Key('expense-amount'),
                  controller: _amount,
                  onChanged: (_) => setState(() => _amountInvalid = false),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.done,
                  style: const TextStyle(
                    color: darkTeal, fontSize: 36, fontWeight: FontWeight.w800,
                    letterSpacing: -1.4,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              )),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: _saving ? null : _pickCurrency,
                style: OutlinedButton.styleFrom(
                  foregroundColor: teal,
                  backgroundColor: _canvas,
                  side: const BorderSide(color: _line),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_currency, style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(width: 4),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                ]),
              ),
            ]),
            if (_amountInvalid) ...[
              const SizedBox(height: 7),
              const Text('Enter a valid positive amount.',
                style: TextStyle(color: Color(0xFFB3261E), fontSize: 12)),
            ],
            const SizedBox(height: 4),
            const Text('Enter the full cost before splitting.',
              style: TextStyle(color: _muted, fontSize: 12)),
          ],
        ),
      ),
      Positioned(
        top: 0,
        left: 16,
        child: ColoredBox(
          color: _canvas,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text('Total amount *', style: TextStyle(
              color: _amountInvalid ? const Color(0xFFD83232) : _muted,
              fontSize: 13, fontWeight: FontWeight.w600,
            )),
          ),
        ),
      ),
    ],
  );

  Widget _settingRow({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
    String? detail,
    Widget? leading,
  }) => InkWell(
    onTap: _saving ? null : onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          leading ?? Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: _canvas, borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: teal, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(
                color: _muted, fontSize: 12, fontWeight: FontWeight.w500,
              )),
              const SizedBox(height: 3),
              Text(value, style: const TextStyle(
                color: darkTeal, fontSize: 14, fontWeight: FontWeight.w700,
              )),
              if (detail != null) ...[
                const SizedBox(height: 4),
                Text(detail, style: const TextStyle(
                  color: _muted, fontSize: 12, height: 1.3,
                )),
              ],
            ],
          )),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, color: _muted, size: 22),
        ],
      ),
    ),
  );

  Widget _notice(String message, {bool warning = false}) {
    final color = warning ? const Color(0xFF956317) : _muted;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: warning ? const Color(0xFFFFF5DF) : Colors.white,
        border: Border.all(color: warning ? const Color(0xFFF2E1B7) : _line),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: color, size: 19),
          const SizedBox(width: 9),
          Expanded(child: Text(message, style: TextStyle(
            color: color, fontSize: 12, height: 1.45,
          ))),
        ],
      ),
    );
  }

  String _sharePreview(double? amount, List<String> ids) {
    if (ids.isEmpty) return 'Choose at least one participant';
    if (_splitMode == 'dont_split') return 'The payer covers this group expense. No shared debt.';
    final count = _peopleCount(ids);
    if (amount == null || !amount.isFinite || amount <= 0) {
      return '$count ${count == 1 ? 'person' : 'people'} selected';
    }
    final perPerson = amount / count;
    return '$count people · ${formatTripMoney(perPerson, _currency)} per person (approx.)';
  }

  Widget _buildEditor(List<TripMember> members) {
    final amount = double.tryParse(_amount.text.trim().replaceAll(',', '.'));
    final payer = _personal ? null : members.firstWhere((member) => member.id == _payerId(members));
    final splitIds = _personal ? <String>[] : _splitIds(members);
    final splitSummary = switch (_splitMode) {
      'everyone' => '${_preserveSavedEveryone ? 'Saved group' : 'Everyone'} (${_peopleCount(splitIds)} people)',
      'individuals' => 'Selected people (${_peopleCount(splitIds)})',
      _ => "Don't split",
    };
    final editing = widget.expense != null;

    return ExpenseEditorFrame(
      title: _solo ? (editing ? 'Edit expense' : 'Add expense') :
        _personal ? (editing ? 'Edit personal expense' : 'Add personal expense') :
        (editing ? 'Edit shared expense' : 'Add shared expense'),
      subtitle: _personal ? 'Only you can see this expense' : _solo
        ? 'Keep track of your spending' : 'Keep track of group spending',
      saveLabel: editing ? 'Save changes' : 'Save expense',
      saving: _saving,
      onSave: () {
        FocusScope.of(context).unfocus();
        _save(members);
      },
      onClose: () => Navigator.pop(context),
      children: [
        if (!editing && !_linkedBooking && _canEditShared && !widget.fixedExpenseType && !_solo) ...[
          _section('Expense type', [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Personal'), icon: Icon(Icons.lock_outline)),
                ButtonSegment(value: false, label: Text('Shared'), icon: Icon(Icons.groups_outlined)),
              ],
              selected: {_personal},
              showSelectedIcon: false,
              onSelectionChanged: _saving ? null : (selected) {
                setState(() {
                  _personal = selected.single;
                  if (!_personal) {
                    _splitMode = 'everyone';
                    _preserveSavedEveryone = false;
                  }
                });
              },
            ),
            const SizedBox(height: 8),
            _notice(_personal
              ? 'Only you can see this expense. It appears only in My budget.'
              : 'This expense appears in Trip budget. Choose how to divide the cost below.'),
          ]),
          const SizedBox(height: 16),
        ],
        _amountCard(),
        const SizedBox(height: 22),
        _section('Expense details', [
          TextField(
            key: const Key('expense-description'),
            controller: _title,
            onChanged: (_) {
              if (_descriptionInvalid) {
                setState(() => _descriptionInvalid = false);
              }
            },
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            decoration: _fieldDecoration('Description *')
              .copyWith(errorText: _descriptionInvalid ? 'Description is required.' : null),
            style: const TextStyle(color: darkTeal, fontSize: 15),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('expense-category'),
            initialValue: _category,
            isExpanded: true,
            dropdownColor: Colors.white,
            style: const TextStyle(color: darkTeal, fontSize: 14, fontWeight: FontWeight.w600),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _muted),
            decoration: _fieldDecoration('Category *'),
            items: [
              if (!categories.containsKey(_category))
                DropdownMenuItem(value: _category, child: Text(_category)),
              for (final entry in categories.entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Row(children: [
                    Icon(entry.value, size: 19, color: teal),
                    const SizedBox(width: 10),
                    Expanded(child: Text(entry.key)),
                  ]),
                ),
            ],
            onChanged: _saving ? null : (value) {
              if (value != null) {
                setState(() => _category = value);
              }
            },
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _line),
          _settingRow(
            label: 'Expense date',
            value: MaterialLocalizations.of(context).formatMediumDate(_date),
            icon: Icons.calendar_month_outlined,
            onTap: () {
              FocusScope.of(context).unfocus();
              _pickDate();
            },
          ),
        ]),
        const SizedBox(height: 22),
        if (!_personal && payer != null && !_solo) _section('Payment & split', [
          _settingRow(
            label: 'Paid by',
            value: payer.labelFor(_currentUid),
            icon: Icons.person_outline_rounded,
            leading: CircleAvatar(
              radius: 20,
              backgroundColor: const Color(0xFFD7EDF1),
              child: Text(payer.initial, style: const TextStyle(
                color: teal, fontWeight: FontWeight.w800,
              )),
            ),
            onTap: () {
              FocusScope.of(context).unfocus();
              _choosePayer(members);
            },
          ),
          const Divider(height: 16, color: _line),
          _settingRow(
            label: 'Split between',
            value: splitSummary,
            detail: _sharePreview(amount, splitIds),
            icon: Icons.groups_outlined,
            onTap: () {
              FocusScope.of(context).unfocus();
              _chooseSplit(members);
            },
          ),
          if (widget.trip.isOwner) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, color: _line),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving ? null : () {
                  FocusScope.of(context).unfocus();
                  showTripMembersSheet(context, widget.trip);
                },
                style: TextButton.styleFrom(
                  foregroundColor: teal,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                label: const Text('Manage participants'),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 22),
        _section('Notes (optional)', [
          TextField(
            key: const Key('expense-notes'),
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            minLines: 3,
            maxLines: 5,
            decoration: _fieldDecoration('Notes (optional)'),
            style: const TextStyle(color: darkTeal, fontSize: 14),
          ),
        ]),
        if (editing) ...[
          const SizedBox(height: 16),
          if (!_personal && !_solo && _hasLegacySplit) ...[
            _notice('This older expense has no saved individual allocation. '
              'Review Paid by and Split between before saving.', warning: true),
            const SizedBox(height: 10),
          ],
          if (!_personal && !_solo) _notice('Changing the payer, currency, amount or split may reset '
            'confirmed payments. Review payment status after saving.'),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _saving ? null : _deleteExpense,
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            label: const Text('Delete expense'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFC62828),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFF0D4D4)),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
        if (tripData == null) {
          return const Center(child: Text('Trip unavailable.'));
        }
        final liveTrip = Trip.fromMap(widget.trip.id, tripData);
        if (!liveTrip.canEdit) {
          return const Center(child: Text('Can view access is read-only.'));
        }
        _canEditShared = liveTrip.canEditExpenses;
        final members = _members(tripData);
        _solo = usesSingleBudget(travelers: liveTrip.effectiveTravelers,
          rosterSize: _membersService.fromTripData(tripData).length);
        if (_solo && widget.expense == null && !_linkedBooking) {
          _personal = true;
        }
        if (_solo && !_personal && members.length == 1) {
          _splitMode = 'dont_split';
          _paidByMemberId = members.single.id;
        }
        if (!_canEditShared && !_personal) {
          if (widget.expense != null || _linkedBooking || widget.fixedExpenseType) {
            return const Center(child: Text('You do not have permission to edit expenses.'));
          }
          _personal = true;
        }
        if (!_personal && members.isEmpty) {
          return const Center(child: Text('No trip members available.'));
        }
        if (_personal && !_canEditShared) {
          return _buildEditor(members);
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
            if (widget.expense == null && widget.preferredCurrency == null &&
                preferred != null && !_currencyInitialized) {
              _currency = preferred;
            }
            _currencyInitialized = true;
            return _buildEditor(members);
          },
        );
      },
    );
  }

  bool _currencyInitialized = false;
}
