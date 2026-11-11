import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../config/api_keys.dart';
import '../models/explore_place.dart';

class ExplorePlaceService {
  static const String _baseUrl = 'https://api.geoapify.com/v2/places';

  static const String _detailsUrl = 'https://api.geoapify.com/v2/place-details';

  final http.Client _client;

  final Map<String, Future<String?>> _imageCache = {};

  ExplorePlaceService({http.Client? client})
    : _client = client ?? http.Client();

  Future<List<ExplorePlace>> getPlaces({
    required double latitude,
    required double longitude,
    required ExplorePlaceCategory category,
    AttractionFilter attractionFilter = AttractionFilter.all,
    List<String>? overrideCategories,
    String? displayCategory,
    int? radius,
  }) async {
    final apiKey = ApiKeys.geoapify;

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
        'limit': '80',
        'lang': 'en',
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

      for (final feature in features) {
        final place = _parsePlace(
          feature,
          category,
          attractionFilter,
          displayCategory,
        );

        if (place != null) {
          placesById[place.id] = place;
        }
      }

      return placesById.values.toList();
    } catch (error) {
      debugPrint('GEOAPIFY ERROR: $error');
      rethrow;
    }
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
    String? displayCategory,
  ) {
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
        _getCategoryName(category, attractionFilter);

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

  final Map<String, Future<String?>> _hoursCache = {};

  Future<String?> getPlaceOpeningHours(String placeId) {
    return _hoursCache.putIfAbsent(
      placeId,
      () => _fetchOpeningHours(placeId),
    );
  }

  Future<String?> _fetchOpeningHours(String placeId) async {
    final apiKey = ApiKeys.geoapify;
    if (apiKey.isEmpty || placeId.isEmpty) return null;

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
          .timeout(const Duration(seconds: 18));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List<dynamic>? ?? [];
      for (final feature in features) {
        if (feature is! Map<String, dynamic>) continue;
        final properties = feature['properties'];
        if (properties is! Map<String, dynamic>) continue;

        final hours = properties['opening_hours']?.toString().trim();
        if (hours != null && hours.isNotEmpty) return hours;

        final datasource = properties['datasource'];
        if (datasource is Map<String, dynamic>) {
          final raw = datasource['raw'];
          if (raw is Map<String, dynamic>) {
            final sourceHours = raw['opening_hours']?.toString().trim();
            if (sourceHours != null && sourceHours.isNotEmpty) {
              return sourceHours;
            }
          }
        }
      }
    } catch (error) {
      debugPrint('GEOAPIFY HOURS: $error');
    }
    return null;
  }

  Future<String?> getPlaceImage(String placeId) {
    return _imageCache.putIfAbsent(placeId, () => _fetchPlaceImage(placeId));
  }

  Future<String?> _fetchPlaceImage(String placeId) async {
    final apiKey = ApiKeys.geoapify;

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
    _hoursCache.clear();
    _client.close();
  }
}
