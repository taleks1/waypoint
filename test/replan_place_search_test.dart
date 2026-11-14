import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/explore/services/explore_place_service.dart';
import 'package:waypoint/features/trips/models/replan_place_type.dart';

void main() {
  test('nightclub requests are independent of old interests', () {
    expect(ReplanPlaceType.infer('add a club'), ReplanPlaceType.nightclub);
    expect(ReplanPlaceType.infer('dodadi klub'), ReplanPlaceType.nightclub);
    expect(ReplanPlaceType.nightclub.categories, ['adult.nightclub']);
  });

  test('strict search rejects wrong country, distance and category', () async {
    Map<String, dynamic> feature(String id, String country, double lat,
        double lon, String category) => {
      'properties': {'place_id': id, 'name': id, 'country_code': country,
        'lat': lat, 'lon': lon, 'categories': [category]},
    };
    final client = MockClient((request) async {
      expect(request.url.queryParameters['categories'], 'adult.nightclub');
      return http.Response(jsonEncode({'features': [
        feature('local', 'es', 36.53, -6.29, 'adult.nightclub'),
        feature('foreign', 'pt', 36.53, -6.29, 'adult.nightclub'),
        feature('far', 'es', 40.42, -3.7, 'adult.nightclub'),
        feature('museum', 'es', 36.53, -6.29, 'entertainment.museum'),
      ]}), 200);
    });
    final service = ExplorePlaceService(client: client, apiKey: 'test');
    try {
      final results = await service.getPlaces(latitude: 36.53, longitude: -6.29,
        category: ExplorePlaceCategory.nightclubs,
        expectedCountryCode: 'ES', strictLocation: true, radius: 10000);
      expect(results.map((item) => item.id), ['local']);
      expect(results.single.category, 'Nightclub');
    } finally {
      service.dispose();
    }
  });
}
