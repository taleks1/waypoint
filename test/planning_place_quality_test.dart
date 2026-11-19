import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/explore/services/explore_place_service.dart';

void main() {
  test('planning prioritizes documented landmarks over nearest minor sites', () async {
    Map<String, dynamic> feature(String id, String name, double lat,
        List<String> categories, Map<String, dynamic> raw) => {
      'properties': {'place_id': id, 'name': name, 'country_code': 'it',
        'lat': lat, 'lon': 12.5, 'categories': categories,
        'datasource': {'raw': raw}},
    };
    final service = ExplorePlaceService(apiKey: 'test', client: MockClient((request) async {
      expect(request.url.queryParameters['limit'], '160');
      return http.Response(jsonEncode({'features': [
        feature('minor', 'Minor site', 41.9, ['tourism.sights'], {}),
        feature('major', 'Famous landmark', 41.91, ['tourism.sights'],
          {'wikipedia': 'en:Famous landmark', 'wikidata': 'Q1'}),
      ]}), 200);
    }));
    addTearDown(service.dispose);
    final places = await service.getPlaces(latitude: 41.9, longitude: 12.5,
      category: ExplorePlaceCategory.attractions, prioritizeQuality: true,
      expectedCountryCode: 'IT', strictLocation: true);
    expect(places.map((place) => place.id), ['major', 'minor']);
  });
}
