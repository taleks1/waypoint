import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class TripCollaborationService {
  static const endpoint = String.fromEnvironment('TRIP_COLLABORATION_ENDPOINT');

  static bool get isConfigured {
    final uri = Uri.tryParse(endpoint);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Future<Map<String, dynamic>> request(
    String operation, {
    String? tripId,
    String? invitationId,
    String? email,
    String? role,
    String? memberId,
  }) async {
    if (!isConfigured) throw StateError('Trip invitations are not configured yet.');
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in first.');
    if (operation == 'inbox' || operation == 'accept' || operation == 'decline') {
      await user.reload();
    }
    final token = await FirebaseAuth.instance.currentUser?.getIdToken(true);
    if (token == null) throw StateError('Sign in first.');
    final response = await http.post(
      Uri.parse(endpoint),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'operation': operation,
        if (tripId != null) 'tripId': tripId,
        if (invitationId != null) 'invitationId': invitationId,
        if (email != null) 'email': email,
        if (role != null) 'role': role,
        if (memberId != null) 'memberId': memberId,
      }),
    ).timeout(const Duration(seconds: 25));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw StateError(data['error']?.toString() ?? 'Could not manage invitation.');
    }
    return data;
  }
}
