import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class GoogleAttribution {
  const GoogleAttribution(this.name, this.url, this.avatar);
  final String name;
  final String url;
  final String avatar;

  static List<GoogleAttribution> read(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (item is Map)
          GoogleAttribution(
            item['name']?.toString() ?? '',
            item['url']?.toString() ?? '',
            item['avatar']?.toString() ?? '',
          ),
  ];
}

class GoogleTopPlace {
  GoogleTopPlace.fromJson(Map<String, dynamic> json)
      : name = json['name']?.toString() ?? 'Place',
        address = json['address']?.toString() ?? '',
        city = json['city']?.toString() ?? '',
        country = json['country']?.toString() ?? '',
        mapsUrl = json['mapsUrl']?.toString() ?? '',
        rating = (json['rating'] as num?)?.toDouble(),
        ratingCount = (json['ratingCount'] as num?)?.toInt(),
        category = json['category']?.toString() ?? '',
        openNow = json['openNow'] as bool?,
        businessStatus = json['businessStatus']?.toString() ?? '',
        priceLevel = json['priceLevel']?.toString() ?? '',
        photoUrl = json['photo'] is Map
            ? (json['photo'] as Map)['url']?.toString() ?? '' : '',
        photoMapsUrl = json['photo'] is Map
            ? (json['photo'] as Map)['mapsUrl']?.toString() ?? '' : '',
        photoAuthors = GoogleAttribution.read(json['photo'] is Map
            ? (json['photo'] as Map)['authors'] : null),
        attributions = GoogleAttribution.read(json['attributions']);

  final String name;
  final String address;
  final String city;
  final String country;
  final String mapsUrl;
  final double? rating;
  final int? ratingCount;
  final String category;
  final bool? openNow;
  final String businessStatus;
  final String priceLevel;
  final String photoUrl;
  final String photoMapsUrl;
  final List<GoogleAttribution> photoAuthors;
  final List<GoogleAttribution> attributions;

  String get status {
    if (businessStatus == 'CLOSED_PERMANENTLY') return 'Permanently closed';
    if (businessStatus == 'CLOSED_TEMPORARILY') return 'Temporarily closed';
    return openNow == null ? '' : openNow! ? 'Open now' : 'Closed now';
  }

  String get priceLabel => switch (priceLevel) {
    'PRICE_LEVEL_FREE' => 'Free',
    'PRICE_LEVEL_INEXPENSIVE' => 'Inexpensive',
    'PRICE_LEVEL_MODERATE' => 'Moderate',
    'PRICE_LEVEL_EXPENSIVE' => 'Expensive',
    'PRICE_LEVEL_VERY_EXPENSIVE' => 'Very expensive',
    _ => '',
  };
}

class GooglePlaceHours {
  GooglePlaceHours.fromJson(Map<String, dynamic> json)
      : weekdays = (json['weekdays'] as List? ?? []).whereType<String>().toList(),
        businessStatus = json['businessStatus']?.toString() ?? '',
        mapsUrl = json['mapsUrl']?.toString() ?? '',
        attributions = GoogleAttribution.read(json['attributions']);

  final List<String> weekdays;
  final String businessStatus;
  final String mapsUrl;
  final List<GoogleAttribution> attributions;

  String? forDate(DateTime date) {
    if (businessStatus == 'CLOSED_PERMANENTLY') return 'Permanently closed';
    if (businessStatus == 'CLOSED_TEMPORARILY') return 'Temporarily closed';
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday'];
    final day = days[date.weekday - 1];
    for (final entry in weekdays) {
      final colon = entry.indexOf(':');
      if (colon < 0) continue;
      final weekday = entry.substring(0, colon).trim().toLowerCase();
      if (weekday == day.toLowerCase() ||
          weekday == day.substring(0, 3).toLowerCase()) {
        final hours = entry.substring(colon + 1).trim();
        if (hours.isNotEmpty) return hours;
      }
    }
    return null;
  }
}

class GoogleTopPlacesService {
  static const endpoint = String.fromEnvironment('GOOGLE_PLACES_ENDPOINT');

  static bool get isConfigured {
    final uri = Uri.tryParse(endpoint);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Future<Map<String, dynamic>> _request(Map<String, dynamic> body) async {
    if (!isConfigured) throw StateError('Google Places is not configured.');
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw StateError('Sign in first.');
    final response = await http.post(
      Uri.parse(endpoint),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 40));
    if (response.statusCode != 200) {
      throw StateError('Google Places returned ${response.statusCode}.');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<List<GoogleTopPlace>> search({
    required String tripId,
    required String category,
  }) async {
    final data = await _request({
      'tripId': tripId, 'category': category, 'operation': 'search',
    });
    return (data['places'] as List? ?? [])
        .whereType<Map<String, dynamic>>().map(GoogleTopPlace.fromJson).toList();
  }

  Future<List<GoogleTopPlace>> popularDestinations() async {
    final data = await _request({'operation': 'popular'});
    return (data['places'] as List? ?? [])
        .whereType<Map<String, dynamic>>().map(GoogleTopPlace.fromJson).toList();
  }

  Future<GooglePlaceHours?> openingHours({
    required String tripId,
    required String activityId,
  }) async {
    final data = await _request({
      'tripId': tripId, 'activityId': activityId, 'operation': 'hours',
    });
    final hours = data['hours'];
    return hours is Map<String, dynamic> ? GooglePlaceHours.fromJson(hours) : null;
  }
}
