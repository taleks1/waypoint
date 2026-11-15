import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// The existing /users/{uid} rules restrict profile access to that account.
/// Merge only the requested trip/currency target so other limits are preserved.
class PersonalTripBudgetService {
  Future<void> save(String tripId, {required double amount, required String currency}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || tripId.isEmpty || !amount.isFinite || amount < 0 ||
        amount > 1000000000 || !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw ArgumentError('Enter a valid personal budget.');
    }
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'personalTripBudgets': {
        tripId: {
          'currency': currency,
          'targets': {currency: amount},
        },
      },
    }, SetOptions(merge: true));
  }
}
