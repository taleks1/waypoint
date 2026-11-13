import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

bool notificationEnabled(Map<String, dynamic>? data, String category) {
  final settings = data?['notifications'] as Map? ?? {};
  return settings['enabled'] != false && settings[category] != false;
}

/// Push is optional; the profile and live trip screens work without permission.
class ProfilePushService {
  static final instance = ProfilePushService._();
  ProfilePushService._();
  StreamSubscription<String>? _refresh;
  String? _token;
  String? _uid;

  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS);

  DocumentReference<Map<String, dynamic>> _device(String uid, String token) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection('devices').doc(token);

  Future<bool> start({bool request = false}) async {
    if (!supported) return false;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = request ? await messaging.requestPermission() : await messaging.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) return false;
      if (defaultTargetPlatform == TargetPlatform.iOS &&
          await messaging.getAPNSToken() == null) return false;
      final token = await messaging.getToken();
      if (token == null || FirebaseAuth.instance.currentUser?.uid != user.uid) return false;
      await _register(user.uid, token);
      await _refresh?.cancel();
      _refresh = messaging.onTokenRefresh.listen((token) {
        if (FirebaseAuth.instance.currentUser?.uid == user.uid) {
          unawaited(_register(user.uid, token).catchError((Object _) {}));
        }
      });
      return true;
    } catch (error) {
      debugPrint('Push registration unavailable: ${error.runtimeType}');
      return false;
    }
  }

  Future<void> _register(String uid, String token) async {
    if (_uid != null && _token != null && (_uid != uid || _token != token)) {
      try { await _device(_uid!, _token!).delete(); } catch (_) {}
    }
    await _device(uid, token).set({'token': token, 'updatedAt': FieldValue.serverTimestamp()});
    _uid = uid;
    _token = token;
  }

  Future<void> stop() async {
    await _refresh?.cancel();
    _refresh = null;
    if (!supported) return;
    final uid = _uid ?? FirebaseAuth.instance.currentUser?.uid;
    try {
      final token = _token ?? await FirebaseMessaging.instance.getToken();
      if (uid != null && token != null) await _device(uid, token).delete();
    } catch (_) {}
    try { await FirebaseMessaging.instance.deleteToken(); } catch (_) {}
    _uid = null;
    _token = null;
  }
}
