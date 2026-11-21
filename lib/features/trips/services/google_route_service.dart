import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../config/api_keys.dart';
import 'route_service.dart';

/// Debug-only, opt-in Routes Essentials requests. No retries, traffic,
/// route matrices or paid waypoint optimization. Cloud quotas remain essential.
class GoogleRouteService {
  GoogleRouteService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static int _attempts = 0;
  static const maxRequestsPerSession = 20;
  static String get _certificate =>
      ApiKeys.googleRoutesAndroidCert.replaceAll(':', '').toUpperCase();

  static bool get configured => kDebugMode && !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      ApiKeys.googleMaps && ApiKeys.googleRoutes &&
      ApiKeys.googleRoutesKey.isNotEmpty &&
      RegExp(r'^[A-F0-9]{40}$').hasMatch(_certificate);

  static bool supports(List<LatLng> stops, List<RouteTransportMode> modes) =>
      stops.length >= 2 && stops.length <= 12 &&
      modes.length == stops.length - 1 &&
      (modes.first == RouteTransportMode.walking ||
       modes.first == RouteTransportMode.driving) &&
      modes.every((mode) => mode == modes.first);

  static Map<String, Object> requestBody(
    List<LatLng> stops, RouteTransportMode mode,
  ) {
    if (!supports(stops, List.filled(stops.isEmpty ? 0 : stops.length - 1, mode))) {
      throw ArgumentError('Unsupported Google Routes Essentials request.');
    }
    Map<String, Object> waypoint(LatLng point) => {
      'location': {'latLng': {
        'latitude': point.latitude, 'longitude': point.longitude,
      }},
    };
    return {
      'origin': waypoint(stops.first),
      'destination': waypoint(stops.last),
      if (stops.length > 2)
        'intermediates': stops.sublist(1, stops.length - 1).map(waypoint).toList(),
      'travelMode': mode == RouteTransportMode.walking ? 'WALK' : 'DRIVE',
      if (mode == RouteTransportMode.driving)
        'routingPreference': 'TRAFFIC_UNAWARE',
      'computeAlternativeRoutes': false,
    };
  }

  Future<CalculatedRoute> calculateRoute({
    required List<LatLng> stops,
    required RouteTransportMode mode,
  }) async {
    if (!configured) throw StateError('Google Routes is not configured.');
    final body = requestBody(stops, mode);
    if (_attempts >= maxRequestsPerSession) {
      throw StateError('Google Routes session limit reached.');
    }
    _attempts++;
    final response = await _client.post(
      Uri.https('routes.googleapis.com', '/directions/v2:computeRoutes'),
      headers: {
        'Content-Type': 'application/json',
        'X-Goog-Api-Key': ApiKeys.googleRoutesKey,
        'X-Android-Package': 'com.example.waypoint',
        'X-Android-Cert': _certificate,
        'X-Goog-FieldMask': 'routes.distanceMeters,routes.duration,'
            'routes.polyline.encodedPolyline,routes.legs.distanceMeters,'
            'routes.legs.duration',
      },
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw StateError('Google Routes unavailable (${response.statusCode}).');
    }
    return parseResponse(response.body, expectedLegs: stops.length - 1);
  }

  static CalculatedRoute parseResponse(String body, {required int expectedLegs}) {
    final decoded = jsonDecode(body);
    final routes = decoded is Map ? decoded['routes'] : null;
    if (routes is! List || routes.isEmpty || routes.first is! Map) {
      throw const FormatException('No Google route found.');
    }
    final route = routes.first as Map;
    double number(Object? value) {
      if (value is num && value.isFinite && value >= 0) return value.toDouble();
      throw const FormatException('Invalid route distance.');
    }
    double duration(Object? value) {
      if (value is String && value.endsWith('s')) {
        final seconds = double.tryParse(value.substring(0, value.length - 1));
        if (seconds != null && seconds.isFinite && seconds >= 0) return seconds;
      }
      throw const FormatException('Invalid route duration.');
    }
    final polyline = route['polyline'];
    final encoded = polyline is Map ? polyline['encodedPolyline'] : null;
    final rawLegs = route['legs'];
    if (encoded is! String || rawLegs is! List || rawLegs.length != expectedLegs) {
      throw const FormatException('Incomplete Google route response.');
    }
    final points = decodePolyline(encoded);
    if (points.length < 2) {
      throw const FormatException('Route geometry is unavailable.');
    }
    final legs = <RouteLegInfo>[];
    for (final leg in rawLegs) {
      if (leg is! Map) throw const FormatException('Invalid route leg.');
      legs.add(RouteLegInfo(
        distanceMeters: number(leg['distanceMeters'] ?? 0),
        durationSeconds: duration(leg['duration']),
      ));
    }
    return CalculatedRoute(
      coordinates: points,
      distanceMeters: number(route['distanceMeters'] ?? 0),
      durationSeconds: duration(route['duration']),
      legs: legs,
    );
  }

  static List<LatLng> decodePolyline(String encoded) {
    var index = 0, latitude = 0, longitude = 0;
    int next() {
      var result = 0, shift = 0;
      while (true) {
        if (index >= encoded.length || shift > 30) {
          throw const FormatException('Invalid encoded polyline.');
        }
        final value = encoded.codeUnitAt(index++) - 63;
        if (value < 0 || value > 63) {
          throw const FormatException('Invalid encoded polyline.');
        }
        result |= (value & 31) << shift;
        if (value < 32) break;
        shift += 5;
      }
      return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
    }
    final points = <LatLng>[];
    while (index < encoded.length) {
      latitude += next();
      longitude += next();
      final lat = latitude / 1e5, lng = longitude / 1e5;
      if (lat.abs() > 90 || lng.abs() > 180) {
        throw const FormatException('Invalid route coordinate.');
      }
      points.add(LatLng(lat, lng));
    }
    return points;
  }

  void dispose() => _client.close();
}
