import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class GoogleTopPlace {
  const GoogleTopPlace({
    required this.name,
    required this.address,
    required this.mapsUrl,
    this.rating,
    this.ratingCount,
    this.attributions = const [],
  });

  final String name;
  final String address;
  final String mapsUrl;
  final double? rating;
  final int? ratingCount;
  final List<({String name, String url})> attributions;

  factory GoogleTopPlace.fromJson(Map<String, dynamic> json) {
    final raw = json['attributions'];
    return GoogleTopPlace(
      name: (json['name'] as String?) ?? 'Place',
      address: (json['address'] as String?) ?? '',
      mapsUrl: (json['mapsUrl'] as String?) ?? '',
      rating: (json['rating'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt(),
      attributions: [
        if (raw is List)
          for (final item in raw)
            if (item is Map && item['name'] is String)
              (
                name: item['name'] as String,
                url: item['url'] as String? ?? '',
              ),
      ],
    );
  }
}

class GoogleTopPlacesService {
  static const endpoint = String.fromEnvironment('GOOGLE_PLACES_ENDPOINT');

  static bool get isConfigured {
    final uri = Uri.tryParse(endpoint);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Future<List<GoogleTopPlace>> search({
    required String tripId,
    required String category,
  }) async {
    if (!isConfigured) {
      throw StateError('Google Places is not configured.');
    }
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw StateError('Sign in first.');
    final response = await http.post(
      Uri.parse(endpoint),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'tripId': tripId,
        'category': category,
      }),
    ).timeout(const Duration(seconds: 25));

    if (response.statusCode != 200) {
      throw StateError('Google Places returned ${response.statusCode}.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final places = data['places'] as List<dynamic>? ?? [];
    return places
        .whereType<Map<String, dynamic>>()
        .map(GoogleTopPlace.fromJson)
        .toList();
  }
}
