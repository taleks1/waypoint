import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../../home/services/profile_push_service.dart';
import '../services/trip_members_service.dart';
import '../services/trip_expense_payment_service.dart';

/// An in-app reminder, calculated live from the current user's unpaid shares.
/// No notification or expense read is attempted for owner-private budgets.
class TripPaymentDot extends StatefulWidget {
  const TripPaymentDot({
    super.key,
    required this.trip,
    this.onTap,
    this.padding = EdgeInsets.zero,
  });

  final Trip trip;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  State<TripPaymentDot> createState() => _TripPaymentDotState();
}

class _TripPaymentDotState extends State<TripPaymentDot> {
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _expensesStream;

  void _subscribe() {
    final ref = FirebaseFirestore.instance.collection('trips').doc(widget.trip.id);
    _tripStream = ref.snapshots();
    _expensesStream = ref.collection('expenses').snapshots();
  }

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser!.uid;
    _profileStream = FirebaseFirestore.instance.collection('users').doc(uid).snapshots();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant TripPaymentDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) _subscribe();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.trip.canReadExpenses) return const SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, profileSnapshot) {
        if (!notificationEnabled(profileSnapshot.data?.data(), 'payments')) {
          return const SizedBox.shrink();
        }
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
            final liveTrip = Trip.fromMap(widget.trip.id, data);
            final attention = expenses.data!.docs.any((doc) =>
                needsPaymentAttention(doc.data(), members,
                    FirebaseAuth.instance.currentUser?.uid,
                    canConfirm: liveTrip.canEditExpenses));
            if (!attention) return const SizedBox.shrink();
            final indicator = Semantics(
              label: 'Payments need attention',
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.red.shade600,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            );
            return Padding(
              padding: widget.padding,
              child: Tooltip(
                message: 'Payments need attention',
                child: widget.onTap == null ? indicator : GestureDetector(
                  onTap: widget.onTap,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(padding: const EdgeInsets.all(4), child: indicator),
                ),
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
