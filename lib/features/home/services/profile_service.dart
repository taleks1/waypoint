import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../trips/services/trip_member_profile_service.dart';

class ProfileService {
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  static const _endpoint = 'https://us-central1-waypoint-app-aleks.cloudfunctions.net';

  User get user => _auth.currentUser!;
  DocumentReference<Map<String, dynamic>> get profile => _db.collection('users').doc(user.uid);

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> body) async {
    final token = await user.getIdToken(true);
    final response = await http.post(Uri.parse('$_endpoint/$name'),
      headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      body: jsonEncode(body)).timeout(const Duration(seconds: 130));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) throw StateError(data['error'] ?? 'Request failed.');
    return data;
  }

  Future<void> ensureProfile() async {
    final current = user;
    await current.reload();
    final refreshed = user;
    final ref = profile;
    final old = (await ref.get()).data() ?? {};
    if (old['deleting'] == true) return;
    final name = refreshed.displayName?.trim() ?? '';
    final email = refreshed.email ?? '';
    await ref.set({
      'uid': refreshed.uid,
      'email': email,
      if (name.isNotEmpty && (old['name'] == null || old['name'] == '')) 'name': name,
      if (refreshed.phoneNumber != null) 'phoneNumber': refreshed.phoneNumber,
    }, SetOptions(merge: true));
    if (old['email'] != null && old['email'] != email) {
      await refreshed.getIdToken(true);
      await syncTrips();
    }
    if (old['username'] == null) {
      try {
        await _call('claimUsername', {});
      } catch (_) {
        // Profile remains usable if the username endpoint is not deployed yet.
      }
    }
  }

  Future<void> savePersonal(Map<String, dynamic> data) async {
    final name = '${data['firstName']} ${data['lastName']}'.trim();
    await profile.set({...data, 'name': name}, SetOptions(merge: true));
    await user.updateDisplayName(name);
    await syncTrips();
  }

  Future<void> changeUsername(String username) async {
    await _call('claimUsername', {'username': username});
  }

  Future<void> changeEmail(String email) async {
    await user.verifyBeforeUpdateEmail(email.trim());
  }

  Future<void> changePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery,
      maxWidth: 800, maxHeight: 800, imageQuality: 82, requestFullMetadata: false);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 3 * 1024 * 1024) throw StateError('Choose a smaller photo (under 3 MB).');
    final contentType = file.mimeType ?? (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
    if (!contentType.startsWith('image/')) throw StateError('Choose an image.');
    final current = user;
    final ref = FirebaseStorage.instance.ref('profilePhotos/${current.uid}/${DateTime.now().millisecondsSinceEpoch}');
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    final url = await ref.getDownloadURL();
    final old = (await profile.get()).data()?['photoPath'] as String?;
    await profile.set({'photoUrl': url, 'photoPath': ref.fullPath}, SetOptions(merge: true));
    await current.updatePhotoURL(url);
    await syncTrips();
    if (old != null && old.startsWith('profilePhotos/${current.uid}/') && old != ref.fullPath) {
      try { await FirebaseStorage.instance.ref(old).delete(); } catch (_) {}
    }
  }

  Future<void> removePhoto() async {
    final old = (await profile.get()).data()?['photoPath'] as String?;
    await profile.set({'photoUrl': '', 'photoPath': FieldValue.delete()}, SetOptions(merge: true));
    await user.updatePhotoURL(null);
    await syncTrips();
    if (old != null && old.startsWith('profilePhotos/${user.uid}/')) {
      try { await FirebaseStorage.instance.ref(old).delete(); } catch (_) {}
    }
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

  Future<void> saveNotification(String key, bool value) async {
    await profile.set({'notifications': {key: value}}, SetOptions(merge: true));
  }

  Future<void> logout() async {
    try { await GoogleSignIn().signOut(); } catch (_) {}
    await _auth.signOut();
  }

  Future<void> deleteAccount() async {
    await _call('deleteWaypointAccount', {'confirm': 'DELETE'});
    await logout();
  }
}
