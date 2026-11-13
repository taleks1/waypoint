import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    final user = credential.user!;

    // Зачувај го името и во Firebase Authentication профилот.
    await user.updateDisplayName(name.trim());

    // Зачувај го профилот во Cloud Firestore.
    await _firestore.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'name': name.trim(),
      'email': email.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    return credential;
  }

  Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    if (email.contains('@')) {
      return _auth.signInWithEmailAndPassword(email: email, password: password);
    }
    final response = await http.post(
      Uri.parse('https://us-central1-waypoint-app-aleks.cloudfunctions.net/usernameLogin'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': email.trim().toLowerCase(), 'password': password}),
    ).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw FirebaseAuthException(code: response.statusCode == 429 ? 'too-many-requests' : 'invalid-credential');
    }
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    return _auth.signInWithCustomToken(result['token'] as String);
  }

  Future<void> logout() async {
    await _auth.signOut();
  }

  User? get currentUser => _auth.currentUser;
}