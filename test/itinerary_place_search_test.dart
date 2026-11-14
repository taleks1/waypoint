import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/explore/services/explore_place_service.dart';

void main() {
  test('place name and category search uses destination and API name filter', () async {
    final service = ExplorePlaceService(apiKey: 'test-key', client: MockClient((request) async {
      expect(request.url.host, 'api.geoapify.com');
      expect(request.url.path, '/v2/places');
      final params = request.url.queryParameters;
      expect(params['name'], 'Coffee');
      expect(params['categories'], 'catering.cafe');
      expect(params['filter'], 'circle:12.5,41.9,12000');
      return http.Response(jsonEncode({
        'features': [
          {'properties': {
            'name': 'Coffee House', 'lat': 41.91, 'lon': 12.51,
            'place_id': 'cafe-1', 'formatted': 'Rome, Italy',
          }},
        ],
      }), 200);
    }));
    addTearDown(service.dispose);
    final places = await service.getPlaces(latitude: 41.9, longitude: 12.5,
      category: ExplorePlaceCategory.cafes, radius: 12000, nameQuery: ' Coffee ');
    expect(places.single.id, 'cafe-1');
    expect(places.single.name, 'Coffee House');
    expect(places.single.category, 'Cafe');
    expect(places.single.latitude, 41.91);
  });

  test('mixed place suggestions keep real category from Geoapify', () async {
    final service = ExplorePlaceService(apiKey: 'test-key', client: MockClient((request) async {
      expect(request.url.queryParameters.containsKey('name'), isFalse);
      return http.Response(jsonEncode({
        'features': [
          {'properties': {
            'name': 'Cafe Example', 'lat': 41.9, 'lon': 12.5,
            'place_id': 'cafe-1', 'categories': ['catering', 'catering.cafe'],
          }},
          {'properties': {
            'name': 'Museum Example', 'lat': 41.91, 'lon': 12.51,
            'place_id': 'museum-1', 'categories': ['entertainment.museum'],
          }},
        ],
      }), 200);
    }));
    addTearDown(service.dispose);
    final places = await service.getPlaces(latitude: 41.9, longitude: 12.5,
      category: ExplorePlaceCategory.attractions,
      overrideCategories: ['catering', 'entertainment.museum'],
      inferCategory: true);
    expect(places.map((place) => place.category), ['Cafe', 'Museum']);
  });
}
