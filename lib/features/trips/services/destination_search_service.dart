import 'dart:convert';

import 'package:http/http.dart' as http;

class Destination {
  final int? id;
  final String city;
  final String country;
  final String countryCode;
  final double latitude;
  final double longitude;
  final String? admin1;
  final int? population;

  const Destination({
    this.id,
    required this.city,
    required this.country,
    required this.countryCode,
    required this.latitude,
    required this.longitude,
    this.admin1,
    this.population,
  });

  String get displayName => '$city, $country';

  Map<String, dynamic> toTripMap() => {
    if (id != null) 'geocodingId': id,
    'city': city, 'country': country, 'countryCode': countryCode,
    'latitude': latitude, 'longitude': longitude,
  };

  static Destination? fromTripMap(Object? value) {
    if (value is! Map || value['city'] is! String ||
        value['country'] is! String || value['latitude'] is! num ||
        value['longitude'] is! num) {
      return null;
    }
    return Destination(
      id: (value['geocodingId'] as num?)?.toInt(),
      city: value['city'] as String, country: value['country'] as String,
      countryCode: value['countryCode'] as String? ?? '',
      latitude: (value['latitude'] as num).toDouble(),
      longitude: (value['longitude'] as num).toDouble(),
    );
  }

  factory Destination.fromJson(Map<String, dynamic> json) {
    return Destination(
      id: (json['id'] as num?)?.toInt(),
      city: json['name'] as String? ?? '',
      country: json['country'] as String? ?? '',
      countryCode: json['country_code'] as String? ?? '',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      admin1: json['admin1'] as String?,
      population: (json['population'] as num?)?.toInt(),
    );
  }
}

class DestinationSearchService {
  static const String _baseUrl =
      'https://geocoding-api.open-meteo.com/v1/search';

  final http.Client _client;

  DestinationSearchService({http.Client? client})
    : _client = client ?? http.Client();

  Future<List<Destination>> search(String query) async {
    final normalizedQuery = query.trim();
    final parts = normalizedQuery.split(',');
    final cityQuery = parts.first.trim();
    final countryQuery = parts.length > 1 ? parts.last.trim().toLowerCase() : '';

    if (cityQuery.length < 2) {
      return [];
    }

    final uri = Uri.parse(_baseUrl).replace(
      queryParameters: {
        'name': cityQuery,
        if (countryQuery.length == 2) 'countryCode': countryQuery.toUpperCase(),
        'count': '20',
        'language': 'en',
        'format': 'json',
      },
    );

    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw Exception('Destination search failed: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final results = decoded['results'];

    if (results == null) {
      return [];
    }

    final locations = results as List<dynamic>;

    return locations
        .map((item) => Destination.fromJson(item as Map<String, dynamic>))
        .where(
          (destination) =>
              destination.city.isNotEmpty && destination.country.isNotEmpty &&
              (countryQuery.isEmpty || destination.country.toLowerCase().contains(countryQuery) ||
                  destination.countryCode.toLowerCase() == countryQuery),
        )
        .toList();
  }

  void dispose() {
    _client.close();
  }
}
