import '../models/explore_place.dart';
import 'google_place_match_service.dart';
import 'native_google_places_service.dart';

/// One bounded Google search for AI destination recommendations. We only keep
/// exact verified Google Place IDs attached to independent Geoapify metadata.
/// Google-derived coordinates, names and photos are not persisted or sent to AI.
class GoogleFirstPlaceDiscovery {
  const GoogleFirstPlaceDiscovery();

  Future<List<ExplorePlace>> rank({
    required List<ExplorePlace> independent,
    required String city,
    required String countryCode,
    required double latitude,
    required double longitude,
    String searchTerm = 'top tourist attractions',
  }) async {
    if (independent.isEmpty || !NativeGooglePlacesService.supported) {
      return independent;
    }
    final google = NativeGooglePlacesService();
    final session = 'ranking-${DateTime.now().microsecondsSinceEpoch}';
    try {
      final results = await google.search(
        query: '$searchTerm in $city',
        latitude: latitude, longitude: longitude,
        session: session,
        countryCode: countryCode,
        categorical: true,
      );
      final seen = <String>{};
      final ranked = <ExplorePlace>[];
      for (final result in results) {
        final match = GooglePlaceMatchService.chooseVerifiedMatch(
          result, independent);
        final googleId = result['id']?.toString() ?? '';
        if (match == null || googleId.isEmpty || !seen.add(match.id)) {
          continue;
        }
        ranked.add(match.withGooglePlaceId(googleId));
      }
      return [
        ...ranked,
        for (final place in independent)
          if (seen.add(place.id)) place,
      ];
    } catch (_) {
      return independent;
    } finally {
      await google.releaseSearch(session);
    }
  }
}
