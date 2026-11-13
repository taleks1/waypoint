import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;

import '../../trips/services/trip_member_profile_service.dart';
import '../../trips/services/trip_service.dart';

class ProfileService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;

  User get user => _auth.currentUser!;
  DocumentReference<Map<String, dynamic>> get profile => _db.collection('users').doc(user.uid);

  Future<void> ensureProfile() async {
    final current = user;
    await current.reload();
    if (_auth.currentUser?.uid != current.uid) return;
    final refreshed = user;
    final ref = profile;
    final old = (await ref.get()).data() ?? {};
    final name = refreshed.displayName?.trim() ?? '';
    final email = refreshed.email ?? '';
    await ref.set({
      'uid': refreshed.uid,
      'email': email,
      if (name.isNotEmpty && (old['name'] == null || old['name'] == '')) 'name': name,
    }, SetOptions(merge: true));
    if (old['email'] != null && old['email'] != email) {
      await refreshed.getIdToken(true);
      await syncTrips();
    }
    if (old['username'] == null) {
      final suffix = refreshed.uid.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final safe = suffix.length > 18 ? suffix.substring(0, 18) : suffix;
      try {
        await changeUsername('user_$safe', onlyIfMissing: true);
      } catch (_) {
        // An existing name can be selected manually if a generated name clashes.
      }
    }
  }

  Future<void> savePersonal(Map<String, dynamic> data) async {
    final name = '${data['firstName']} ${data['lastName']}'.trim();
    await profile.set({...data, 'name': name}, SetOptions(merge: true));
    await user.updateDisplayName(name);
    await syncTrips();
  }

  Future<void> changeUsername(String username, {bool onlyIfMissing = false}) async {
    final name = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(name)) {
      throw StateError('Use 3–24 letters, numbers or underscores.');
    }
    final uid = user.uid;
    final ref = profile;
    final target = _db.collection('usernames').doc(name);
    await _db.runTransaction((tx) async {
      final data = (await tx.get(ref)).data() ?? {};
      final old = data['username'] as String?;
      if (onlyIfMissing && old != null) return;
      if (old == name) return;
      final existing = await tx.get(target);
      if (existing.exists && existing.data()?['uid'] != uid) {
        throw StateError('Username already taken. Choose another.');
      }
      final previous = old == null ? null : _db.collection('usernames').doc(old);
      final previousDoc = previous == null ? null : await tx.get(previous);
      if (previous != null && previousDoc?.data()?['uid'] == uid) {
        tx.delete(previous);
      }
      if (!existing.exists) tx.set(target, {'uid': uid});
      tx.set(ref, {'uid': uid, 'username': name}, SetOptions(merge: true));
    });
  }

  /// Change the actual Firebase Auth credential; never store passwords
  /// in Firestore. Google-only users can add an email/password credential.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.length < 6) {
      throw StateError('Use at least 6 characters for your new password.');
    }
    final current = user;
    final email = current.email;
    if (email == null || email.isEmpty) {
      throw StateError('An email address is required.');
    }
    final hasPassword = current.providerData.any((p) => p.providerId == 'password');
    if (hasPassword) {
      if (currentPassword.isEmpty) throw StateError('Enter your current password.');
      await reauthenticate(password: currentPassword);
      if (_auth.currentUser?.uid != current.uid) {
        throw StateError('Your session changed. Please sign in again.');
      }
      await current.updatePassword(newPassword);
    } else {
      await reauthenticate();
      if (_auth.currentUser?.uid != current.uid) {
        throw StateError('Your session changed. Please sign in again.');
      }
      await current.linkWithCredential(EmailAuthProvider.credential(
        email: email, password: newPassword,
      ));
    }
    await current.reload();
  }

  Future<void> changeEmail(String email) async {
    await user.verifyBeforeUpdateEmail(email.trim());
  }

  Future<void> savePhone(String phone, {required String countryCode}) async {
    final value = phone.trim();
    if (value.isNotEmpty && !RegExp(r'^\+[1-9][0-9]{6,14}$').hasMatch(value)) {
      throw StateError('Enter a valid international phone number.');
    }
    await profile.set({
      'phoneNumber': value,
      'phoneCountryCode': countryCode,
    }, SetOptions(merge: true));
  }

  Future<void> changePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery,
      maxWidth: 320, maxHeight: 320, imageQuality: 65, requestFullMetadata: false);
    if (file == null) return;
    final source = img.decodeImage(await file.readAsBytes());
    if (source == null) throw StateError('Choose a supported image, such as JPG or PNG.');
    final resized = img.copyResize(source, width: source.width >= source.height ? 320 : null,
        height: source.height > source.width ? 320 : null);
    var bytes = img.encodeJpg(resized, quality: 72);
    if (bytes.length > 100000) {
      bytes = img.encodeJpg(resized, quality: 48);
    }
    if (bytes.isEmpty || bytes.length > 100000) {
      throw StateError('Choose a smaller photo (under 100 KB after resizing).');
    }
    await profile.set({
      'photoBytes': Blob(bytes), 'photoUrl': '', 'photoPath': FieldValue.delete(),
    }, SetOptions(merge: true));
    await user.updatePhotoURL(null);
    await syncTrips();
  }

  Future<void> removePhoto() async {
    await profile.set({'photoBytes': FieldValue.delete(), 'photoUrl': '',
      'photoPath': FieldValue.delete()}, SetOptions(merge: true));
    await user.updatePhotoURL(null);
    await syncTrips();
  }

  Future<void> syncTrips() async {
    final uid = user.uid;
    final trips = _db.collection('trips');
    final owned = await trips.where('userId', isEqualTo: uid).get();
    final shared = await trips.where('collaboratorIds', arrayContains: uid).get();
    for (final trip in [...owned.docs, ...shared.docs]) {
      await TripMemberProfileService().syncCurrentUser(trip.id);
    }
  }

  Future<void> saveNotification(bool value) async {
    await profile.set({
      'notifications': {'enabled': value},
    }, SetOptions(mergeFields: ['notifications']));
  }

  Future<void> logout() async {
    try { await GoogleSignIn().signOut(); } catch (_) {}
    await _auth.signOut();
  }

  Future<void> reauthenticate({String? password}) async {
    final current = user;
    if (password != null) {
      final email = current.email;
      if (email == null) throw StateError('No email available.');
      await current.reauthenticateWithCredential(EmailAuthProvider.credential(email: email, password: password));
    } else if (current.providerData.any((p) => p.providerId == 'google.com')) {
      final google = await GoogleSignIn().signIn();
      if (google == null) throw StateError('Verification cancelled.');
      final tokens = await google.authentication;
      await current.reauthenticateWithCredential(GoogleAuthProvider.credential(
        accessToken: tokens.accessToken, idToken: tokens.idToken));
    } else {
      throw StateError('Sign in again with your original account provider.');
    }
    await current.getIdToken(true);
  }

  Future<void> _deleteCollection(CollectionReference<Map<String, dynamic>> collection) async {
    while (true) {
      final snapshot = await collection.limit(200).get(const GetOptions(source: Source.server));
      if (snapshot.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  /// Client-side cleanup on Spark. Other users' financial records are not
  /// deleted; the current active membership is anonymized and removed.
  Future<void> deleteAccount() async {
    final current = user;
    final uid = current.uid;
    final ref = profile;
    final trips = _db.collection('trips');
    final owned = await trips.where('userId', isEqualTo: uid).get(const GetOptions(source: Source.server));
    for (final trip in owned.docs) {
      await TripService().deleteTrip(trip.id);
    }
    final shared = await trips.where('collaboratorIds', arrayContains: uid).get(const GetOptions(source: Source.server));
    for (final trip in shared.docs) {
      await TripService().forgetTripMembership(trip.id);
    }
    final invitations = _db.collection('tripInvitations');
    final email = current.email?.trim().toLowerCase() ?? '';
    final incoming = email.isEmpty ? null : await invitations.where('email', isEqualTo: email)
        .get(const GetOptions(source: Source.server));
    final outgoing = await invitations.where('ownerId', isEqualTo: uid).get(const GetOptions(source: Source.server));
    final refs = {
      for (final doc in outgoing.docs) doc.id: doc.reference,
      if (incoming != null) for (final doc in incoming.docs) doc.id: doc.reference,
    };
    for (final invitation in refs.values) {
      await invitation.delete();
    }
    await _deleteCollection(ref.collection('savedPlaces'));
    await _deleteCollection(ref.collection('devices'));
    await _db.runTransaction((tx) async {
      final data = (await tx.get(ref)).data();
      final username = data?['username'] as String?;
      if (username != null) {
        final index = _db.collection('usernames').doc(username);
        final entry = await tx.get(index);
        if (entry.data()?['uid'] == uid) tx.delete(index);
      }
      tx.delete(ref);
    });
    // Auth deletion must be last, while Firestore cleanup is still authorized.
    await current.delete();
    await logout();
  }
}
).hasMatch(value)) {
      throw StateError('Enter a valid international phone number.');
    }
    await profile.set({
      'phoneNumber': value,
      'phoneCountryCode': countryCode,
    }, SetOptions(merge: true));
  }

  Future<void> changePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery,
      maxWidth: 320, maxHeight: 320, imageQuality: 65, requestFullMetadata: false);
    if (file == null) return;
    final source = img.decodeImage(await file.readAsBytes());
    if (source == null) throw StateError('Choose a supported image, such as JPG or PNG.');
    final resized = img.copyResize(source, width: source.width >= source.height ? 320 : null,
        height: source.height > source.width ? 320 : null);
    var bytes = img.encodeJpg(resized, quality: 72);
    if (bytes.length > 100000) {
      bytes = img.encodeJpg(resized, quality: 48);
    }
    if (bytes.isEmpty || bytes.length > 100000) {
      throw StateError('Choose a smaller photo (under 100 KB after resizing).');
    }
    await profile.set({
      'photoBytes': Blob(bytes), 'photoUrl': '', 'photoPath': FieldValue.delete(),
    }, SetOptions(merge: true));
    await user.updatePhotoURL(null);
    await syncTrips();
  }

  Future<void> removePhoto() async {
    await profile.set({'photoBytes': FieldValue.delete(), 'photoUrl': '',
      'photoPath': FieldValue.delete()}, SetOptions(merge: true));
    await user.updatePhotoURL(null);
    await syncTrips();
  }

  Future<void> syncTrips() async {
    final uid = user.uid;
    final trips = _db.collection('trips');
    final owned = await trips.where('userId', isEqualTo: uid).get();
    final shared = await trips.where('collaboratorIds', arrayContains: uid).get();
    for (final trip in [...owned.docs, ...shared.docs]) {
      await TripMemberProfileService().syncCurrentUser(trip.id);
    }
  }

  Future<void> saveNotification(bool value) async {
    await profile.set({
      'notifications': {'enabled': value},
    }, SetOptions(mergeFields: ['notifications']));
  }

  Future<void> logout() async {
    try { await GoogleSignIn().signOut(); } catch (_) {}
    await _auth.signOut();
  }

  Future<void> reauthenticate({String? password}) async {
    final current = user;
    if (password != null) {
      final email = current.email;
      if (email == null) throw StateError('No email available.');
      await current.reauthenticateWithCredential(EmailAuthProvider.credential(email: email, password: password));
    } else if (current.providerData.any((p) => p.providerId == 'google.com')) {
      final google = await GoogleSignIn().signIn();
      if (google == null) throw StateError('Verification cancelled.');
      final tokens = await google.authentication;
      await current.reauthenticateWithCredential(GoogleAuthProvider.credential(
        accessToken: tokens.accessToken, idToken: tokens.idToken));
    } else {
      throw StateError('Sign in again with your original account provider.');
    }
    await current.getIdToken(true);
  }

  Future<void> _deleteCollection(CollectionReference<Map<String, dynamic>> collection) async {
    while (true) {
      final snapshot = await collection.limit(200).get(const GetOptions(source: Source.server));
      if (snapshot.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  /// Client-side cleanup on Spark. Other users' financial records are not
  /// deleted; the current active membership is anonymized and removed.
  Future<void> deleteAccount() async {
    final current = user;
    final uid = current.uid;
    final ref = profile;
    final trips = _db.collection('trips');
    final owned = await trips.where('userId', isEqualTo: uid).get(const GetOptions(source: Source.server));
    for (final trip in owned.docs) {
      await TripService().deleteTrip(trip.id);
    }
    final shared = await trips.where('collaboratorIds', arrayContains: uid).get(const GetOptions(source: Source.server));
    for (final trip in shared.docs) {
      await TripService().forgetTripMembership(trip.id);
    }
    final invitations = _db.collection('tripInvitations');
    final email = current.email?.trim().toLowerCase() ?? '';
    final incoming = email.isEmpty ? null : await invitations.where('email', isEqualTo: email)
        .get(const GetOptions(source: Source.server));
    final outgoing = await invitations.where('ownerId', isEqualTo: uid).get(const GetOptions(source: Source.server));
    final refs = {
      for (final doc in outgoing.docs) doc.id: doc.reference,
      if (incoming != null) for (final doc in incoming.docs) doc.id: doc.reference,
    };
    for (final invitation in refs.values) {
      await invitation.delete();
    }
    await _deleteCollection(ref.collection('savedPlaces'));
    await _deleteCollection(ref.collection('devices'));
    await _db.runTransaction((tx) async {
      final data = (await tx.get(ref)).data();
      final username = data?['username'] as String?;
      if (username != null) {
        final index = _db.collection('usernames').doc(username);
        final entry = await tx.get(index);
        if (entry.data()?['uid'] == uid) tx.delete(index);
      }
      tx.delete(ref);
    });
    // Auth deletion must be last, while Firestore cleanup is still authorized.
    await current.delete();
    await logout();
  }
}
