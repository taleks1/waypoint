import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/trip_members_service.dart';
import '../services/trip_expense_payment_service.dart';
import 'trip_expense_sheet.dart';

/// An in-app reminder, calculated live from the current user's unpaid shares.
/// No notification or expense read is attempted for owner-private budgets.
class TripPaymentReminder extends StatefulWidget {
  const TripPaymentReminder({
    super.key,
    required this.trip,
    required this.onTap,
  });

  final Trip trip;
  final VoidCallback onTap;

  @override
  State<TripPaymentReminder> createState() => _TripPaymentReminderState();
}

class _TripPaymentReminderState extends State<TripPaymentReminder> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _expensesStream;

  void _subscribe() {
    final ref = FirebaseFirestore.instance.collection('trips').doc(widget.trip.id);
    _tripStream = ref.snapshots();
    _expensesStream = ref.collection('expenses').snapshots();
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant TripPaymentReminder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) _subscribe();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.trip.canReadExpenses) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _tripStream,
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        if (snapshot.hasError || data == null ||
            !Trip.fromMap(widget.trip.id, data).canReadExpenses) {
          return const SizedBox.shrink();
        }
        final members = TripMembersService().fromTripData(data);
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _expensesStream,
          builder: (context, expenses) {
            if (expenses.hasError || !expenses.hasData) return const SizedBox.shrink();
            final due = unpaidExpenseTotals(
              expenses.data!.docs.map((doc) => doc.data()),
              members, FirebaseAuth.instance.currentUser?.uid,
            );
            if (due.isEmpty) return const SizedBox.shrink();
            final amount = due.entries.map((entry) =>
                formatTripMoney(entry.value, entry.key)).join(' · ');
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined,
                    color: Colors.deepOrange),
                title: const Text('Payment reminder',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${widget.trip.displayTitle}\nYou still need to pay $amount'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onTap,
              ),
            );
          },
        );
      },
    );
  }
}
