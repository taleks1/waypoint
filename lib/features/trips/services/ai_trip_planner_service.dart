import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/ai_trip_preferences.dart';

class AiTripPlannerService {
  static const endpoint = String.fromEnvironment('AI_TRIP_PLANNER_ENDPOINT');

  static bool get isConfigured {
    final uri = Uri.tryParse(endpoint);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Future<AiTripPreferences> interpret(String prompt) async {
    if (!isConfigured) throw StateError('AI planning is not configured yet.');
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw StateError('Please sign in first.');
    final response = await http.post(
      Uri.parse(endpoint),
      headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
      body: jsonEncode({'prompt': prompt}),
    ).timeout(const Duration(seconds: 45));
    if (response.statusCode == 429) {
      throw StateError('AI request limit reached. Try again tomorrow.');
    }
    if (response.statusCode != 200) {
      throw StateError('Could not interpret your trip. Please try again.');
    }
    return AiTripPreferences.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }
}
