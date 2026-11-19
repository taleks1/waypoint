import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waypoint/features/explore/services/explore_place_service.dart';
import 'package:waypoint/features/trips/services/popular_place_discovery.dart';

void main() {
  test('forward geocoding verifies category and country through details', () async {
    final service = ExplorePlaceService(apiKey: 'test', client: MockClient((request) async {
      if (request.url.path == '/v1/geocode/search') {
        expect(request.url.queryParameters['text'], 'Colosseo, Rome');
        return http.Response(jsonEncode({'features': [
          {'properties': {'place_id': 'colosseum', 'result_type': 'amenity'}},
        ]}), 200);
      }
      expect(request.url.queryParameters['id'], 'colosseum');
      Map<String, Object> row(String id, String country, String category) => {
        'properties': {'place_id': id, 'name': 'Colosseo', 'country_code': country,
          'lat': 41.89, 'lon': 12.49, 'categories': [category]},
      };
      return http.Response(jsonEncode({'features': [
        row('colosseum', 'it', 'tourism.sights.archaeological_site'),
        row('wrong-country', 'fr', 'tourism.sights'),
        row('wrong-category', 'it', 'catering.restaurant'),
      ]}), 200);
    }));
    addTearDown(service.dispose);
    final result = await service.findNamedPlaces(name: 'Colosseo', city: 'Rome',
      countryCode: 'IT', latitude: 41.9, longitude: 12.5,
      categories: ['tourism.sights']);
    expect(result.map((p) => p.id), ['colosseum']);
  });
  test('Rome seeds are local and do not leak into other destinations', () {
    expect(PopularPlaceDiscovery.landmarkSeeds('Roma', 'IT').first, contains('Colosseo'));
    expect(PopularPlaceDiscovery.landmarkSeeds('Paris', 'FR'), isEmpty);
  });
}
