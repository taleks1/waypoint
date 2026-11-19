import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Personal purchases are stored under the signed-in user's private namespace,
/// never in trips/{tripId}/expenses.
class PersonalExpenseService {
  static bool isPrivateReference(DocumentReference<Map<String, dynamic>> ref) {
    final parts = ref.path.split('/');
    return parts.length == 4 && parts[0] == 'users' && parts[2] == 'personalExpenses';
  }

  CollectionReference<Map<String, dynamic>> _collection() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to manage personal expenses.');
    return FirebaseFirestore.instance.collection('users').doc(uid).collection('personalExpenses');
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watch(String tripId) =>
      _collection().where('tripId', isEqualTo: tripId).snapshots();

  Future<void> save({required String tripId, required String title,
    required double amount, required String currency, required String category,
    required String note, required DateTime date,
    DocumentSnapshot<Map<String, dynamic>>? existing, String? activityId}) async {
    if (tripId.isEmpty || title.trim().isEmpty || title.length > 300 ||
        !amount.isFinite || amount <= 0 || amount > 1000000000 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency) || category.length > 80 || note.length > 10000) {
      throw ArgumentError('Enter a valid personal expense.');
    }
    final collection = _collection();
    final data = <String, dynamic>{
      'tripId': tripId, 'title': title.trim(), 'amount': amount,
      'currency': currency, 'category': category, 'note': note,
      'date': Timestamp.fromDate(date),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (existing == null) {
      data['createdAt'] = FieldValue.serverTimestamp();
      if (activityId != null) {
        data['activityId'] = activityId;
      }
      await collection.add(data);
      return;
    }
    if (existing.reference.parent.path != collection.path ||
        existing.data()?['tripId'] != tripId) {
      throw StateError('Invalid personal expense.');
    }
    await existing.reference.update(data);
  }
}
