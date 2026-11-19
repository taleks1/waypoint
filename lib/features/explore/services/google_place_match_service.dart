import 'package:latlong2/latlong.dart';

import '../models/explore_place.dart';
import 'explore_place_service.dart';

/// Google drives discovery, while Geoapify supplies independently sourced
/// long-lived metadata for trips whenever a verified match exists.
/// Google-provided names/coordinates/photos are NEVER copied into Firestore.
class GooglePlaceMatchService {
  static const _distance = Distance();

  static String _name(String value) => value.toLowerCase().trim()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ').trim();

  static bool _sameName(String a, String b) {
    final first = _name(a), second = _name(b);
    if (first.isEmpty || second.isEmpty) return false;
    if (first == second) return true;
    // Independent sources may include a city or local-language qualifier.
    return first.length >= 8 && second.length >= 8 &&
      (first.startsWith('$second ') || second.startsWith('$first '));
  }

  static ExplorePlace? chooseVerifiedMatch(
    Map<String, dynamic> google,
    List<ExplorePlace> candidates,
  ) {
    final lat = (google['latitude'] as num?)?.toDouble();
    final lon = (google['longitude'] as num?)?.toDouble();
    final name = google['name']?.toString() ?? '';
    if (lat == null || lon == null || name.isEmpty) return null;
    final center = LatLng(lat, lon);
    final matches = <(ExplorePlace, double)>[];
    for (final candidate in candidates) {
      if (!_sameName(name, candidate.name)) continue;
      final distance = _distance.as(LengthUnit.Meter,
        center, LatLng(candidate.latitude, candidate.longitude));
      if (distance <= 250) matches.add((candidate, distance));
    }
    matches.sort((a, b) => a.$2.compareTo(b.$2));
    if (matches.isEmpty) return null;
    // Multiple branches near each other must not silently cross-link IDs.
    if (matches.length > 1 && matches[1].$2 - matches.first.$2 < 80) {
      return null;
    }
    return matches.first.$1;
  }

  Future<ExplorePlace?> findIndependentMatch(
    Map<String, dynamic> google, {
    ExplorePlaceService? service,
    String? countryCode,
  }) async {
    final lat = (google['latitude'] as num?)?.toDouble();
    final lon = (google['longitude'] as num?)?.toDouble();
    final name = google['name']?.toString().trim() ?? '';
    if (lat == null || lon == null || name.isEmpty) return null;
    final owned = service == null;
    final geo = service ?? ExplorePlaceService();
    try {
      final candidates = await geo.getPlaces(
        latitude: lat, longitude: lon,
        category: ExplorePlaceCategory.attractions,
        radius: 1600, nameQuery: name,
        inferCategory: true,
        expectedCountryCode: countryCode,
        strictLocation: countryCode?.isNotEmpty == true,
        overrideCategories: const [
          'tourism', 'heritage', 'building.historic', 'entertainment',
          'leisure', 'catering', 'accommodation', 'commercial',
          'adult.nightclub', 'beach', 'natural', 'religion',
        ],
      );
      return chooseVerifiedMatch(google, candidates);
    } catch (_) {
      return null;
    } finally {
      if (owned) geo.dispose();
    }
  }
}
