import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:waypoint/features/trips/services/google_route_service.dart';
import 'package:waypoint/features/trips/services/route_service.dart';

void main() {
  const a = LatLng(38.5, -120.2);
  const b = LatLng(40.7, -120.95);
  const c = LatLng(43.252, -126.453);

  test('Essentials driving request avoids traffic and waypoint optimization', () {
    final body = GoogleRouteService.requestBody([a, b, c], RouteTransportMode.driving);
    expect(body['travelMode'], 'DRIVE');
    expect(body['routingPreference'], 'TRAFFIC_UNAWARE');
    expect(body.containsKey('optimizeWaypointOrder'), isFalse);
    expect(body['computeAlternativeRoutes'], isFalse);
    expect(body['intermediates'], hasLength(1));
    final walk = GoogleRouteService.requestBody([a, b], RouteTransportMode.walking);
    expect(walk['travelMode'], 'WALK');
    expect(walk.containsKey('routingPreference'), isFalse);
    expect(walk.containsKey('optimizeWaypointOrder'), isFalse);
    expect(walk['computeAlternativeRoutes'], isFalse);
  });

  test('only uniform walking and driving with up to ten intermediates', () {
    expect(GoogleRouteService.supports(List.filled(12, a),
      List.filled(11, RouteTransportMode.walking)), isTrue);
    expect(GoogleRouteService.supports(List.filled(13, a),
      List.filled(12, RouteTransportMode.walking)), isFalse);
    expect(GoogleRouteService.supports([a, b], [RouteTransportMode.transit]), isFalse);
    expect(GoogleRouteService.supports([a, b, c],
      [RouteTransportMode.walking, RouteTransportMode.driving]), isFalse);
    expect(GoogleRouteService.supports([], []), isFalse);
  });

  test('decodes route geometry, duration and per-leg metrics', () {
    final route = GoogleRouteService.parseResponse(jsonEncode({
      'routes': [{
        'distanceMeters': 3000, 'duration': '180.5s',
        'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
        'legs': [
          {'distanceMeters': 1000, 'duration': '60s'},
          {'distanceMeters': 2000, 'duration': '120.5s'},
        ],
      }],
    }), expectedLegs: 2);
    expect(route.coordinates, [a, b, c]);
    expect(route.durationSeconds, 180.5);
    expect(route.legs.last.distanceMeters, 2000);
    expect(() => GoogleRouteService.decodePolyline('_'), throwsFormatException);
    expect(() => GoogleRouteService.parseResponse('{}', expectedLegs: 1),
      throwsFormatException);
  });
}
