import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:waypoint/features/explore/services/explore_place_service.dart';

void main() {
  http.Response details() => http.Response(jsonEncode({
    'features': [
      {
        'properties': {
          'opening_hours': 'Mo-Su 09:00-17:00',
          'wiki_and_media': {'image': 'https://example.org/photo.jpg'},
        },
      },
    ],
  }), 200);

  test('image and hours share the same in-flight details request', () async {
    var calls = 0;
    final service = ExplorePlaceService(apiKey: 'test', client: MockClient((request) async {
      calls++;
      expect(request.url.path, '/v2/place-details');
      expect(request.url.queryParameters['id'], 'place1');
      return details();
    }));
    addTearDown(service.dispose);
    final results = await Future.wait([
      service.getPlaceImage('place1'),
      service.getPlaceOpeningHours('place1'),
    ]);
    expect(results, ['https://example.org/photo.jpg', 'Mo-Su 09:00-17:00']);
    expect(await service.getPlaceImage('place1'), results.first);
    expect(calls, 1);
  });

  test('failed details can be retried and different IDs stay separate', () async {
    var calls = 0;
    final service = ExplorePlaceService(apiKey: 'test', client: MockClient((request) async {
      calls++;
      return calls == 1 ? http.Response('', 503) : details();
    }));
    addTearDown(service.dispose);
    expect(await service.getPlaceImage('place1'), isNull);
    expect(await service.getPlaceOpeningHours('place1'), 'Mo-Su 09:00-17:00');
    expect(await service.getPlaceImage('place2'), 'https://example.org/photo.jpg');
    expect(calls, 3);
  });
}
