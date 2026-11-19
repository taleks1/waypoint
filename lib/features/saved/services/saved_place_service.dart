import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/saved_place.dart';

class SavedPlaceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> _savedPlacesRef() {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Корисникот не е најавен.');
    }

    return _firestore
        .collection('users')
        .doc(user.uid)
        .collection('savedPlaces');
  }

  Stream<List<SavedPlace>> getSavedPlaces() {
    return _savedPlacesRef().snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        return SavedPlace.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  Future<bool> isSaved(String placeId) async {
    final document = await _savedPlacesRef().doc(placeId).get();

    return document.exists;
  }

  Future<void> savePlace(SavedPlace place) async {
    await _savedPlacesRef().doc(place.id).set(place.toMap());
  }

  Future<void> removePlace(String placeId) async {
    await _savedPlacesRef().doc(placeId).delete();
  }

  /// Delete all document aliases of a saved identity, without creating a
  /// second copy when an older document used a different key.
  Future<void> removePlaces(Iterable<String> placeIds) async {
    final collection = _savedPlacesRef();
    final batch = _firestore.batch();
    for (final id in placeIds.toSet()) {
      batch.delete(collection.doc(id));
    }
    await batch.commit();
  }

  Future<void> toggleSavedPlace(SavedPlace place) async {
    final document = _savedPlacesRef().doc(place.id);

    final snapshot = await document.get();

    if (snapshot.exists) {
      await document.delete();
    } else {
      await document.set(place.toMap());
    }
  }
}
