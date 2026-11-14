import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Budget metadata must not live on the shared trip document, because
/// Firestore document reads cannot hide individual fields.
class TripBudgetSettingsService {
  final _db = FirebaseFirestore.instance;

  static const fields = [
    'budgetCurrency', 'budgetTargets', 'budgetTargetEUR', 'memberBudgetTargets',
  ];

  DocumentReference<Map<String, dynamic>> _trip(String tripId) =>
      _db.collection('trips').doc(tripId);

  DocumentReference<Map<String, dynamic>> document(String tripId) =>
      _trip(tripId).collection('budget').doc('settings');

  Stream<DocumentSnapshot<Map<String, dynamic>>> watch(String tripId) =>
      document(tripId).snapshots();

  /// The owner migrates legacy targets atomically. No amounts are lost if
  /// an existing private settings document already has newer values.
  Future<void> migrate(String tripId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final trip = _trip(tripId);
    final settings = document(tripId);
    await _db.runTransaction((transaction) async {
      final data = (await transaction.get(trip)).data();
      if (data == null || data['userId'] != uid) return;
      final legacy = <String, dynamic>{
        for (final field in fields)
          if (data.containsKey(field)) field: data[field],
      };
      final user = FirebaseAuth.instance.currentUser;
      final email = user?.email?.trim() ?? '';
      final name = user?.displayName?.trim() ?? '';
      final updates = <String, dynamic>{
        if (email.isNotEmpty && data['ownerEmail'] != email) 'ownerEmail': email,
        if (name.isNotEmpty && data['ownerName'] != name) 'ownerName': name,
      };
      if (legacy.isNotEmpty) {
        final existing = (await transaction.get(settings)).data() ?? {};
        transaction.set(settings, _mergeSettings(legacy, existing), SetOptions(merge: true));
        for (final field in legacy.keys) {
          updates[field] = FieldValue.delete();
        }
      }
      if (updates.isNotEmpty) transaction.update(trip, updates);
    });
  }

  /// A new trip has no legacy budget to migrate. Keep its target private
  /// and write it directly once the parent trip exists.
  Future<void> setInitialTarget(String tripId, {
    required double amount,
    required String currency,
  }) async {
    if (!amount.isFinite || amount <= 0 || !RegExp(r'^[A-Z]{3}
    await migrate(tripId);
    await document(tripId).set(values, SetOptions(merge: true));
  }

  Map<String, dynamic> _mergeSettings(Map<String, dynamic> legacy,
      Map<String, dynamic> current) {
    final result = Map<String, dynamic>.of(legacy);
    for (final entry in current.entries) {
      final previous = result[entry.key];
      result[entry.key] = previous is Map && entry.value is Map
          ? _mergeSettings(Map<String, dynamic>.from(previous),
              Map<String, dynamic>.from(entry.value as Map))
          : entry.value;
    }
    return result;
  }

  /// A legacy fallback keeps existing trips usable while their owner migrates.
  /// Call only after checking the current user's expense-read permission.
  Map<String, dynamic> merged(Map<String, dynamic> tripData,
      Map<String, dynamic>? privateData) => _mergeSettings({
    for (final field in fields)
      if (tripData.containsKey(field)) field: tripData[field],
  }, privateData ?? {});
}
).hasMatch(currency)) {
      throw ArgumentError('Enter a valid budget and currency.');
    }
    await document(tripId).set({
      'budgetCurrency': currency,
      'budgetTargets': {currency: amount},
    }, SetOptions(merge: true));
  }

  Future<void> update(String tripId, Map<String, dynamic> values) async {
    await migrate(tripId);
    await document(tripId).set(values, SetOptions(merge: true));
  }

  Map<String, dynamic> _mergeSettings(Map<String, dynamic> legacy,
      Map<String, dynamic> current) {
    final result = Map<String, dynamic>.of(legacy);
    for (final entry in current.entries) {
      final previous = result[entry.key];
      result[entry.key] = previous is Map && entry.value is Map
          ? _mergeSettings(Map<String, dynamic>.from(previous),
              Map<String, dynamic>.from(entry.value as Map))
          : entry.value;
    }
    return result;
  }

  /// A legacy fallback keeps existing trips usable while their owner migrates.
  /// Call only after checking the current user's expense-read permission.
  Map<String, dynamic> merged(Map<String, dynamic> tripData,
      Map<String, dynamic>? privateData) => _mergeSettings({
    for (final field in fields)
      if (tripData.containsKey(field)) field: tripData[field],
  }, privateData ?? {});
}
