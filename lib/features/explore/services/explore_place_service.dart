import 'dart:convert';

import 'package:latlong2/latlong.dart';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../config/api_keys.dart';
import '../models/explore_place.dart';

class ExplorePlaceService {
  static const String _baseUrl = 'https://api.geoapify.com/v2/places';

  static const String _detailsUrl = 'https://api.geoapify.com/v2/place-details';

  final http.Client _client;
  final String _apiKey;

  final Map<String, Future<String?>> _imageCache = {};

  ExplorePlaceService({http.Client? client, String? apiKey})
    : _client = client ?? http.Client(), _apiKey = apiKey ?? ApiKeys.geoapify;

  Future<List<ExplorePlace>> getPlaces({
    required double latitude,
    required double longitude,
    required ExplorePlaceCategory category,
    AttractionFilter attractionFilter = AttractionFilter.all,
    List<String>? overrideCategories,
    String? displayCategory,
    int? radius,
    String? nameQuery,
    bool inferCategory = false,
    String? expectedCountryCode,
    bool strictLocation = false,
    bool prioritizeQuality = false,
  }) async {
    final apiKey = _apiKey;

    if (apiKey.isEmpty) {
      throw Exception('Geoapify API key is missing.');
    }

    final categories = overrideCategories ?? _getFilters(category, attractionFilter);

    final searchRadius =
        radius ?? (category == ExplorePlaceCategory.attractions ? 12000 : 5000);

    final uri = Uri.parse(_baseUrl).replace(
      queryParameters: {
        'categories': categories.join(','),
        'filter': 'circle:$longitude,$latitude,$searchRadius',
        'bias': 'proximity:$longitude,$latitude',
        'limit': prioritizeQuality ? '160' : '80',
        'lang': 'en',
        if (nameQuery != null && nameQuery.trim().isNotEmpty)
          'name': nameQuery.trim(),
        'apiKey': apiKey,
      },
    );

    try {
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 25));

      if (response.statusCode != 200) {
        throw Exception(
          'Geoapify returned status '
          '${response.statusCode}: ${response.body}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      final features = data['features'] as List<dynamic>? ?? [];

      final placesById = <String, ExplorePlace>{};
      final qualityById = <String, int>{};

      for (final feature in features) {
        if (strictLocation && !_matchesLocal(feature, latitude, longitude,
            searchRadius, expectedCountryCode, categories)) {
          continue;
        }
        final place = _parsePlace(
          feature,
          category,
          attractionFilter,
          displayCategory,
          inferCategory: inferCategory,
        );

        if (place != null) {
          placesById[place.id] = place;
          if (prioritizeQuality) {
            qualityById[place.id] = _qualityScore(feature, place);
          }
        }
      }

      final result = placesById.values.toList();
      if (prioritizeQuality) {
        final originalOrder = {for (var i = 0; i < result.length; i++) result[i].id: i};
        result.sort((a, b) {
          final quality = (qualityById[b.id] ?? 0).compareTo(qualityById[a.id] ?? 0);
          return quality != 0 ? quality : originalOrder[a.id]!.compareTo(originalOrder[b.id]!);
        });
      }
      return result;
    } catch (error) {
      debugPrint('GEOAPIFY ERROR: $error');
      rethrow;
    }
  }

  // Independent OSM/Geoapify signals, not invented star ratings.
  // Distance remains the tie-breaker through the original provider order.
  int _qualityScore(dynamic feature, ExplorePlace place) {
    final p = (feature as Map)['properties'] as Map;
    final source = p['datasource'];
    final raw = source is Map && source['raw'] is Map
        ? source['raw'] as Map : const <String, dynamic>{};
    final media = p['wiki_and_media'];
    bool present(Object? value) => value != null && value.toString().trim().isNotEmpty;
    final categories = p['categories'];
    bool has(String prefix) => categories is List && categories.whereType<String>()
        .any((value) => value == prefix || value.startsWith('$prefix.'));
    var score = 0;
    if (has('heritage.unesco') || raw['heritage']?.toString() == '1') score += 40;
    if (present(raw['wikipedia']) || (media is Map && present(media['wikipedia']))) score += 24;
    if (present(raw['wikidata']) || (media is Map && present(media['wikidata']))) score += 12;
    if (has('tourism.attraction') || raw['tourism'] == 'attraction') score += 12;
    if (has('entertainment.museum') || has('tourism.sights.castle')) score += 10;
    if (present(raw['website']) || present(raw['contact:website']) || present(p['website'])) score += 3;
    if (present(raw['opening_hours']) || present(p['opening_hours'])) score += 3;
    if (RegExp(r'^\d+, double latitude, double longitude,
      int radius, String? countryCode, List<String> categories) {
    if (feature is! Map || feature['properties'] is! Map) return false;
    final p = feature['properties'] as Map;
    if (countryCode == null || countryCode.isEmpty ||
        p['country_code']?.toString().toUpperCase() != countryCode.toUpperCase()) {
      return false;
    }
    final lat = p['lat'], lon = p['lon'];
    if (lat is! num || lon is! num || !lat.isFinite || !lon.isFinite ||
        lat.abs() > 90 || lon.abs() > 180) {
      return false;
    }
    final distance = const Distance().as(LengthUnit.Meter,
      LatLng(latitude, longitude), LatLng(lat.toDouble(), lon.toDouble()));
    if (distance > radius) return false;
    final actual = p['categories'];
    return actual is List && actual.whereType<String>().any((value) =>
      categories.any((requested) => value == requested || value.startsWith('$requested.')));
  }

  List<String> _getFilters(
    ExplorePlaceCategory category,
    AttractionFilter attractionFilter,
  ) {
    switch (category) {
      case ExplorePlaceCategory.attractions:
        return _getAttractionFilters(attractionFilter);

      case ExplorePlaceCategory.restaurants:
        return ['catering.restaurant'];

      case ExplorePlaceCategory.cafes:
        return ['catering.cafe'];

      case ExplorePlaceCategory.bars:
        return ['catering.bar', 'catering.pub'];

      case ExplorePlaceCategory.nightclubs:
        return ['adult.nightclub'];
    }
  }

  List<String> _getAttractionFilters(AttractionFilter filter) {
    switch (filter) {
      case AttractionFilter.all:
        return [
          'tourism.sights',
          'tourism.attraction',
          'heritage',
          'building.historic',
          'entertainment.museum',
          'entertainment.culture.gallery',
          'leisure.park',
          'beach',
          'national_park',
          'natural.mountain',
          'entertainment.zoo',
          'entertainment.aquarium',
          'entertainment.theme_park',
        ];

      // Historical landmarks, castles,
      // monuments, ruins and UNESCO sites.
      case AttractionFilter.historical:
        return [
          'tourism.sights',
          'tourism.sights.archaeological_site',
          'tourism.sights.castle',
          'tourism.sights.fort',
          'tourism.sights.ruines',
          'tourism.sights.memorial.monument',
          'tourism.sights.building',
          'heritage',
          'heritage.unesco',
          'building.historic',
        ];

      // Churches, mosques, monasteries,
      // synagogues and other religious places.

      case AttractionFilter.religiousSites:
        return [
          // Site verski objekti
          'religion.place_of_worship',
          'tourism.sights.place_of_worship',

          // Crkvi i katedrali
          'tourism.sights.place_of_worship.church',
          'tourism.sights.place_of_worship.cathedral',
          'tourism.sights.place_of_worship.chapel',

          // Manastiri
          'tourism.sights.monastery',

          // Dzamii
          'tourism.sights.place_of_worship.mosque',
          'religion.place_of_worship.islam',

          // Sinagogi
          'tourism.sights.place_of_worship.synagogue',
          'religion.place_of_worship.judaism',

          // Hramovi
          'tourism.sights.place_of_worship.temple',
        ];

      case AttractionFilter.museums:
        return [
          'entertainment.museum',
          'entertainment.culture.gallery',
          'entertainment.culture.arts_centre',
          'tourism.attraction.artwork',
        ];

      case AttractionFilter.nature:
        return [
          'leisure.park',
          'beach',
          'national_park',
          'natural.forest',
          'natural.mountain',
          'natural.protected_area',
          'leisure.park.garden',
        ];

      case AttractionFilter.photoSpots:
        return [
          'tourism.attraction.viewpoint',
          'tourism.attraction.fountain',
          'tourism.attraction.artwork',
          'tourism.sights.memorial.monument',
          'tourism.sights.tower',
        ];

      case AttractionFilter.entertainment:
        return [
          'entertainment.zoo',
          'entertainment.aquarium',
          'entertainment.theme_park',
          'entertainment.water_park',
          'entertainment.culture.theatre',
          'entertainment.planetarium',
        ];
    }
  }

  ExplorePlace? _parsePlace(
    dynamic feature,
    ExplorePlaceCategory category,
    AttractionFilter attractionFilter,
    String? displayCategory, {
    bool inferCategory = false,
  }) {
    if (feature is! Map<String, dynamic>) {
      return null;
    }

    final properties = feature['properties'];

    if (properties is! Map<String, dynamic>) {
      return null;
    }

    final name = properties['name']?.toString().trim() ?? '';

    if (name.isEmpty) {
      return null;
    }

    final latitude = (properties['lat'] as num?)?.toDouble();

    final longitude = (properties['lon'] as num?)?.toDouble();

    if (latitude == null || longitude == null) {
      return null;
    }

    final placeId = properties['place_id']?.toString() ?? '';

    if (placeId.isEmpty) {
      return null;
    }

    final address =
        properties['formatted']?.toString() ??
        properties['address_line1']?.toString() ??
        '';

    final categoryName = displayCategory ??
        (inferCategory ? _categoryFromProperties(properties) :
          _getCategoryName(category, attractionFilter));

    return ExplorePlace(
      id: placeId,
      name: name,
      category: categoryName,
      latitude: latitude,
      longitude: longitude,
      address: address,
      description: categoryName,
    );
  }


  String _categoryFromProperties(Map<String, dynamic> properties) {
    final raw = properties['categories'];
    final categories = raw is List ? raw.whereType<String>() : <String>[];
    bool has(String prefix) => categories.any((value) =>
        value == prefix || value.startsWith('$prefix.'));
    if (has('catering.cafe')) return 'Cafe';
    if (has('catering.restaurant') || has('catering.fast_food')) return 'Restaurant';
    if (has('catering.bar') || has('catering.pub')) return 'Bar';
    if (has('adult.nightclub')) return 'Nightclub';
    if (has('accommodation')) return 'Accommodation';
    if (has('entertainment.museum')) return 'Museum';
    if (has('entertainment.culture.gallery')) return 'Gallery';
    if (has('leisure.park') || has('natural') || has('beach')) return 'Nature';
    if (has('commercial')) return 'Shopping';
    if (has('catering')) return 'Food & drink';
    return 'Attraction';
  }

  String _getCategoryName(
    ExplorePlaceCategory category,
    AttractionFilter attractionFilter,
  ) {
    switch (category) {
      case ExplorePlaceCategory.attractions:
        if (attractionFilter == AttractionFilter.all) {
          return 'Attraction';
        }
        return attractionFilter.label;

      case ExplorePlaceCategory.restaurants:
        return 'Restaurant';

      case ExplorePlaceCategory.cafes:
        return 'Cafe';

      case ExplorePlaceCategory.bars:
        return 'Bar';

      case ExplorePlaceCategory.nightclubs:
        return 'Nightclub';
    }
  }

  final Map<String, Future<String?>> _openingHoursCache = {};

  Future<String?> getPlaceOpeningHours(String placeId) {
    return _openingHoursCache.putIfAbsent(
      placeId,
      () => _fetchOpeningHours(placeId),
    );
  }

  Future<String?> _fetchOpeningHours(String placeId) async {
    if (_apiKey.isEmpty || placeId.isEmpty) return null;
    try {
      final uri = Uri.parse(_detailsUrl).replace(queryParameters: {
        'id': placeId,
        'features': 'details',
        'lang': 'en',
        'apiKey': _apiKey,
      });
      final response = await _client.get(uri)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final features = json['features'] as List<dynamic>? ?? [];
      for (final feature in features) {
        if (feature is! Map<String, dynamic>) continue;
        final properties = feature['properties'];
        if (properties is! Map<String, dynamic>) continue;
        final hours = properties['opening_hours'];
        if (hours is String && hours.trim().isNotEmpty) return hours.trim();
        final source = properties['datasource'];
        if (source is Map) {
          final raw = source['raw'];
          if (raw is Map) {
            final value = raw['opening_hours'];
            if (value is String && value.trim().isNotEmpty) {
              return value.trim();
            }
          }
        }
      }
    } catch (error) {
      debugPrint('PLACE OPENING HOURS: $error');
    }
    return null;
  }

  Future<String?> getPlaceImage(String placeId) {
    return _imageCache.putIfAbsent(placeId, () => _fetchPlaceImage(placeId));
  }

  Future<String?> _fetchPlaceImage(String placeId) async {
    final apiKey = _apiKey;

    if (apiKey.isEmpty) {
      return null;
    }

    try {
      final uri = Uri.parse(_detailsUrl).replace(
        queryParameters: {
          'id': placeId,
          'features': 'details',
          'lang': 'en',
          'apiKey': apiKey,
        },
      );

      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        debugPrint('GEOAPIFY IMAGE ERROR: ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      final features = data['features'] as List<dynamic>? ?? [];

      for (final feature in features) {
        if (feature is! Map<String, dynamic>) {
          continue;
        }

        final properties = feature['properties'];

        if (properties is! Map<String, dynamic>) {
          continue;
        }

        final wikiAndMedia = properties['wiki_and_media'];

        if (wikiAndMedia is! Map<String, dynamic>) {
          continue;
        }

        final imageUrl = wikiAndMedia['image']?.toString();

        if (imageUrl == null || imageUrl.isEmpty) {
          continue;
        }

        final parsedUri = Uri.tryParse(imageUrl);

        if (parsedUri != null &&
            (parsedUri.scheme == 'https' || parsedUri.scheme == 'http') &&
            parsedUri.host.isNotEmpty) {
          return imageUrl;
        }
      }

      return null;
    } catch (error) {
      debugPrint('PLACE IMAGE ERROR: $error');
      return null;
    }
  }

  void dispose() {
    _imageCache.clear();
    _openingHoursCache.clear();
    _client.close();
  }
}
).hasMatch(place.name.trim())) score -= 8;
    return score;
  }

  bool _matchesLocal(dynamic feature, double latitude, double longitude,
      int radius, String? countryCode, List<String> categories) {
    if (feature is! Map || feature['properties'] is! Map) return false;
    final p = feature['properties'] as Map;
    if (countryCode == null || countryCode.isEmpty ||
        p['country_code']?.toString().toUpperCase() != countryCode.toUpperCase()) {
      return false;
    }
    final lat = p['lat'], lon = p['lon'];
    if (lat is! num || lon is! num || !lat.isFinite || !lon.isFinite ||
        lat.abs() > 90 || lon.abs() > 180) {
      return false;
    }
    final distance = const Distance().as(LengthUnit.Meter,
      LatLng(latitude, longitude), LatLng(lat.toDouble(), lon.toDouble()));
    if (distance > radius) return false;
    final actual = p['categories'];
    return actual is List && actual.whereType<String>().any((value) =>
      categories.any((requested) => value == requested || value.startsWith('$requested.')));
  }

  List<String> _getFilters(
    ExplorePlaceCategory category,
    AttractionFilter attractionFilter,
  ) {
    switch (category) {
      case ExplorePlaceCategory.attractions:
        return _getAttractionFilters(attractionFilter);

      case ExplorePlaceCategory.restaurants:
        return ['catering.restaurant'];

      case ExplorePlaceCategory.cafes:
        return ['catering.cafe'];

      case ExplorePlaceCategory.bars:
        return ['catering.bar', 'catering.pub'];

      case ExplorePlaceCategory.nightclubs:
        return ['adult.nightclub'];
    }
  }

  List<String> _getAttractionFilters(AttractionFilter filter) {
    switch (filter) {
      case AttractionFilter.all:
        return [
          'tourism.sights',
          'tourism.attraction',
          'heritage',
          'building.historic',
          'entertainment.museum',
          'entertainment.culture.gallery',
          'leisure.park',
          'beach',
          'national_park',
          'natural.mountain',
          'entertainment.zoo',
          'entertainment.aquarium',
          'entertainment.theme_park',
        ];

      // Historical landmarks, castles,
      // monuments, ruins and UNESCO sites.
      case AttractionFilter.historical:
        return [
          'tourism.sights',
          'tourism.sights.archaeological_site',
          'tourism.sights.castle',
          'tourism.sights.fort',
          'tourism.sights.ruines',
          'tourism.sights.memorial.monument',
          'tourism.sights.building',
          'heritage',
          'heritage.unesco',
          'building.historic',
        ];

      // Churches, mosques, monasteries,
      // synagogues and other religious places.

      case AttractionFilter.religiousSites:
        return [
          // Site verski objekti
          'religion.place_of_worship',
          'tourism.sights.place_of_worship',

          // Crkvi i katedrali
          'tourism.sights.place_of_worship.church',
          'tourism.sights.place_of_worship.cathedral',
          'tourism.sights.place_of_worship.chapel',

          // Manastiri
          'tourism.sights.monastery',

          // Dzamii
          'tourism.sights.place_of_worship.mosque',
          'religion.place_of_worship.islam',

          // Sinagogi
          'tourism.sights.place_of_worship.synagogue',
          'religion.place_of_worship.judaism',

          // Hramovi
          'tourism.sights.place_of_worship.temple',
        ];

      case AttractionFilter.museums:
        return [
          'entertainment.museum',
          'entertainment.culture.gallery',
          'entertainment.culture.arts_centre',
          'tourism.attraction.artwork',
        ];

      case AttractionFilter.nature:
        return [
          'leisure.park',
          'beach',
          'national_park',
          'natural.forest',
          'natural.mountain',
          'natural.protected_area',
          'leisure.park.garden',
        ];

      case AttractionFilter.photoSpots:
        return [
          'tourism.attraction.viewpoint',
          'tourism.attraction.fountain',
          'tourism.attraction.artwork',
          'tourism.sights.memorial.monument',
          'tourism.sights.tower',
        ];

      case AttractionFilter.entertainment:
        return [
          'entertainment.zoo',
          'entertainment.aquarium',
          'entertainment.theme_park',
          'entertainment.water_park',
          'entertainment.culture.theatre',
          'entertainment.planetarium',
        ];
    }
  }

  ExplorePlace? _parsePlace(
    dynamic feature,
    ExplorePlaceCategory category,
    AttractionFilter attractionFilter,
    String? displayCategory, {
    bool inferCategory = false,
  }) {
    if (feature is! Map<String, dynamic>) {
      return null;
    }

    final properties = feature['properties'];

    if (properties is! Map<String, dynamic>) {
      return null;
    }

    final name = properties['name']?.toString().trim() ?? '';

    if (name.isEmpty) {
      return null;
    }

    final latitude = (properties['lat'] as num?)?.toDouble();

    final longitude = (properties['lon'] as num?)?.toDouble();

    if (latitude == null || longitude == null) {
      return null;
    }

    final placeId = properties['place_id']?.toString() ?? '';

    if (placeId.isEmpty) {
      return null;
    }

    final address =
        properties['formatted']?.toString() ??
        properties['address_line1']?.toString() ??
        '';

    final categoryName = displayCategory ??
        (inferCategory ? _categoryFromProperties(properties) :
          _getCategoryName(category, attractionFilter));

    return ExplorePlace(
      id: placeId,
      name: name,
      category: categoryName,
      latitude: latitude,
      longitude: longitude,
      address: address,
      description: categoryName,
    );
  }


  String _categoryFromProperties(Map<String, dynamic> properties) {
    final raw = properties['categories'];
    final categories = raw is List ? raw.whereType<String>() : <String>[];
    bool has(String prefix) => categories.any((value) =>
        value == prefix || value.startsWith('$prefix.'));
    if (has('catering.cafe')) return 'Cafe';
    if (has('catering.restaurant') || has('catering.fast_food')) return 'Restaurant';
    if (has('catering.bar') || has('catering.pub')) return 'Bar';
    if (has('adult.nightclub')) return 'Nightclub';
    if (has('accommodation')) return 'Accommodation';
    if (has('entertainment.museum')) return 'Museum';
    if (has('entertainment.culture.gallery')) return 'Gallery';
    if (has('leisure.park') || has('natural') || has('beach')) return 'Nature';
    if (has('commercial')) return 'Shopping';
    if (has('catering')) return 'Food & drink';
    return 'Attraction';
  }

  String _getCategoryName(
    ExplorePlaceCategory category,
    AttractionFilter attractionFilter,
  ) {
    switch (category) {
      case ExplorePlaceCategory.attractions:
        if (attractionFilter == AttractionFilter.all) {
          return 'Attraction';
        }
        return attractionFilter.label;

      case ExplorePlaceCategory.restaurants:
        return 'Restaurant';

      case ExplorePlaceCategory.cafes:
        return 'Cafe';

      case ExplorePlaceCategory.bars:
        return 'Bar';

      case ExplorePlaceCategory.nightclubs:
        return 'Nightclub';
    }
  }

  final Map<String, Future<String?>> _openingHoursCache = {};

  Future<String?> getPlaceOpeningHours(String placeId) {
    return _openingHoursCache.putIfAbsent(
      placeId,
      () => _fetchOpeningHours(placeId),
    );
  }

  Future<String?> _fetchOpeningHours(String placeId) async {
    if (_apiKey.isEmpty || placeId.isEmpty) return null;
    try {
      final uri = Uri.parse(_detailsUrl).replace(queryParameters: {
        'id': placeId,
        'features': 'details',
        'lang': 'en',
        'apiKey': _apiKey,
      });
      final response = await _client.get(uri)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final features = json['features'] as List<dynamic>? ?? [];
      for (final feature in features) {
        if (feature is! Map<String, dynamic>) continue;
        final properties = feature['properties'];
        if (properties is! Map<String, dynamic>) continue;
        final hours = properties['opening_hours'];
        if (hours is String && hours.trim().isNotEmpty) return hours.trim();
        final source = properties['datasource'];
        if (source is Map) {
          final raw = source['raw'];
          if (raw is Map) {
            final value = raw['opening_hours'];
            if (value is String && value.trim().isNotEmpty) {
              return value.trim();
            }
          }
        }
      }
    } catch (error) {
      debugPrint('PLACE OPENING HOURS: $error');
    }
    return null;
  }

  Future<String?> getPlaceImage(String placeId) {
    return _imageCache.putIfAbsent(placeId, () => _fetchPlaceImage(placeId));
  }

  Future<String?> _fetchPlaceImage(String placeId) async {
    final apiKey = _apiKey;

    if (apiKey.isEmpty) {
      return null;
    }

    try {
      final uri = Uri.parse(_detailsUrl).replace(
        queryParameters: {
          'id': placeId,
          'features': 'details',
          'lang': 'en',
          'apiKey': apiKey,
        },
      );

      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        debugPrint('GEOAPIFY IMAGE ERROR: ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      final features = data['features'] as List<dynamic>? ?? [];

      for (final feature in features) {
        if (feature is! Map<String, dynamic>) {
          continue;
        }

        final properties = feature['properties'];

        if (properties is! Map<String, dynamic>) {
          continue;
        }

        final wikiAndMedia = properties['wiki_and_media'];

        if (wikiAndMedia is! Map<String, dynamic>) {
          continue;
        }

        final imageUrl = wikiAndMedia['image']?.toString();

        if (imageUrl == null || imageUrl.isEmpty) {
          continue;
        }

        final parsedUri = Uri.tryParse(imageUrl);

        if (parsedUri != null &&
            (parsedUri.scheme == 'https' || parsedUri.scheme == 'http') &&
            parsedUri.host.isNotEmpty) {
          return imageUrl;
        }
      }

      return null;
    } catch (error) {
      debugPrint('PLACE IMAGE ERROR: $error');
      return null;
    }
  }

  void dispose() {
    _imageCache.clear();
    _openingHoursCache.clear();
    _client.close();
  }
}
