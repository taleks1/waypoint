import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Only the display identity is copied to a trip. No access to another
/// user's private profile document is required.
class TripMemberProfileService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  Future<void> syncCurrentUser(String tripId) async {
    final user = _auth.currentUser;
    final email = user?.email?.trim().toLowerCase() ?? '';
    if (user == null || email.isEmpty || email.length > 254) return;
    try {
      var name = user.displayName?.trim() ?? '';
      var photo = user.photoURL?.trim() ?? '';
      final profile = (await _db.collection('users').doc(user.uid).get()).data();
      final storedName = profile?['name']?.toString().trim() ?? '';
      if (storedName.isNotEmpty) name = storedName;
      if (profile?.containsKey('photoUrl') == true) {
        photo = profile?['photoUrl']?.toString().trim() ?? '';
      }
      if (name.isEmpty) name = email;
      if (name.length > 120) name = name.substring(0, 120);
      final uri = Uri.tryParse(photo);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
          photo.length > 2048 || photo.contains(' ')) {
        photo = '';
      }
      if (_auth.currentUser?.uid != user.uid) return;
      final ref = _db.collection('trips').doc(tripId);
      final data = (await ref.get()).data();
      if (data == null) return;
      final previous = (data['memberProfiles'] as Map?)?[user.uid];
      final photoRef = ref.collection('memberPhotos').doc(user.uid);
      final bytes = profile?['photoBytes'];
      final existingPhoto = (await photoRef.get()).data()?['bytes'];
      if (bytes is Blob) {
        if (existingPhoto is! Blob || !listEquals(existingPhoto.bytes, bytes.bytes)) {
          await photoRef.set({'bytes': bytes});
        }
      } else if (existingPhoto != null) {
        await photoRef.delete();
      }
      if (previous is Map && previous['name'] == name &&
          previous['email'] == email && previous['photoUrl'] == photo) {
        return;
      }
      await ref.update({
        FieldPath(['memberProfiles', user.uid]): {
          'name': name,
          'email': email,
          'photoUrl': photo,
        },
      });
    } catch (error) {
      // A profile sync must never block opening or accepting a trip.
      debugPrint('Trip profile sync unavailable: ${error.runtimeType}');
    }
  }
}
