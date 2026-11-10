import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../config/api_keys.dart';

enum RouteTransportMode { walking, driving, cycling, transit }

extension RouteTransportModeInfo on RouteTransportMode {
  String get label {
    switch (this) {
      case RouteTransportMode.walking:
        return 'Walking';
      case RouteTransportMode.driving:
        return 'Driving';
      case RouteTransportMode.cycling:
        return 'Cycling';
      case RouteTransportMode.transit:
        return 'Public Transit';
    }
  }

  String get apiValue {
    switch (this) {
      case RouteTransportMode.walking:
        return 'walk';
      case RouteTransportMode.driving:
        return 'drive';
      case RouteTransportMode.cycling:
        return 'bicycle';
      case RouteTransportMode.transit:
        return 'transit';
    }
  }
}

class RouteLegInfo {
  final double distanceMeters;
  final double durationSeconds;

  const RouteLegInfo({
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

class CalculatedRoute {
  final List<LatLng> coordinates;
  final double distanceMeters;
  final double durationSeconds;
  final List<RouteLegInfo> legs;

  const CalculatedRoute({
    required this.coordinates,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.legs,
  });
}

class RouteService {
  RouteService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<CalculatedRoute> calculateRoute({
    required List<LatLng> stops,
    required RouteTransportMode mode,
  }) async {
    if (stops.length < 2) {
      throw ArgumentError('Add at least two places to calculate a route.');
    }

    if (stops.length > 25) {
      throw ArgumentError('This version supports up to 25 stops per day.');
    }

    final apiKey = ApiKeys.geoapify;

    if (apiKey.isEmpty) {
      throw StateError('GEOAPIFY_API_KEY is missing.');
    }

    final waypoints = stops
        .map((point) => '${point.latitude},${point.longitude}')
        .join('|');

    final uri = Uri.https('api.geoapify.com', '/v1/routing', {
      'waypoints': waypoints,
      'mode': mode.apiValue,
      'type': mode == RouteTransportMode.transit ? 'balanced' : 'short',
      'format': 'geojson',
      'units': 'metric',
      'apiKey': apiKey,
    });

    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 429) {
      throw StateError('Geoapify rate limit reached. Try again later.');
    }

    if (response.statusCode == 403 || response.statusCode == 401) {
      throw StateError('Geoapify rejected the API key or routing access.');
    }

    if (response.statusCode != 200) {
      throw StateError('Geoapify Routing error (${response.statusCode}).');
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid routing response.');
    }

    final features = decoded['features'];

    if (features is! List || features.isEmpty) {
      throw StateError(
        'No ${mode.label.toLowerCase()} route found '
        'for these places.',
      );
    }

    final feature = features.first;

    if (feature is! Map<String, dynamic>) {
      throw const FormatException('Unexpected route feature.');
    }

    final properties = feature['properties'];
    final geometry = feature['geometry'];

    if (properties is! Map<String, dynamic> ||
        geometry is! Map<String, dynamic>) {
      throw const FormatException('Route details are missing.');
    }

    final distance = (properties['distance'] as num?)?.toDouble();

    final duration = (properties['time'] as num?)?.toDouble();

    if (distance == null || duration == null) {
      throw const FormatException('Route distance or duration is missing.');
    }

    final coordinates = <LatLng>[];

    void addLine(dynamic line) {
      if (line is! List) return;

      for (final position in line) {
        if (position is! List || position.length < 2) {
          continue;
        }

        final longitude = position[0];
        final latitude = position[1];

        if (latitude is! num || longitude is! num) {
          continue;
        }

        final point = LatLng(latitude.toDouble(), longitude.toDouble());

        if (coordinates.isEmpty || coordinates.last != point) {
          coordinates.add(point);
        }
      }
    }

    final rawCoordinates = geometry['coordinates'];

    if (geometry['type'] == 'MultiLineString' && rawCoordinates is List) {
      for (final line in rawCoordinates) {
        addLine(line);
      }
    } else if (geometry['type'] == 'LineString') {
      addLine(rawCoordinates);
    }

    if (coordinates.length < 2) {
      throw const FormatException('Route geometry is not available.');
    }

    final legs = <RouteLegInfo>[];
    final rawLegs = properties['legs'];

    if (rawLegs is List) {
      for (final leg in rawLegs) {
        if (leg is! Map<String, dynamic>) {
          continue;
        }

        final legDistance = (leg['distance'] as num?)?.toDouble();

        final legTime = (leg['time'] as num?)?.toDouble();

        if (legDistance != null && legTime != null) {
          legs.add(
            RouteLegInfo(distanceMeters: legDistance, durationSeconds: legTime),
          );
        }
      }
    }

    debugPrint(
      'Loaded ${mode.label} route '
      'with ${coordinates.length} points.',
    );

    return CalculatedRoute(
      coordinates: coordinates,
      distanceMeters: distance,
      durationSeconds: duration,
      legs: legs,
    );
  }

  void dispose() {
    _client.close();
  }
}
