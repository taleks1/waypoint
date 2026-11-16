import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/personal_trip_budget.dart';

/// One private document per trip, separate from profile/username validation.
class PersonalTripBudgetService {
  DocumentReference<Map<String, dynamic>> _document(String tripId) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || tripId.isEmpty) throw StateError('Sign in to manage your budget.');
    return FirebaseFirestore.instance.collection('users').doc(uid)
        .collection('personalTripBudgets').doc(tripId);
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watch(String tripId) =>
      _document(tripId).snapshots();

  Future<void> save(String tripId, {required double amount, required String currency,
      PersonalTripBudget legacy = const PersonalTripBudget()}) async {
    if (!amount.isFinite || amount < 0 || amount > 1000000000 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw ArgumentError('Enter a valid personal budget.');
    }
    final ref = _document(tripId);
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final previous = snapshot.exists ? PersonalTripBudget.fromRecord(snapshot.data()) : legacy;
      transaction.set(ref, {
        'currency': currency,
        'targets': {
          for (final entry in previous.targets.entries)
            if (entry.value <= 1000000000) entry.key: entry.value,
          currency: amount,
        },
      });
    });
  }
}
