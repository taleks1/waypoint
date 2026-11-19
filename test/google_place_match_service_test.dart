import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/explore/services/google_place_match_service.dart';

void main() {
  const colosseum = ExplorePlace(
    id: 'geo-colosseum',
    name: 'Colosseum',
    category: 'Attraction',
    latitude: 41.8902, longitude: 12.4923,
  );
  const anotherNearbyName = ExplorePlace(
    id: 'geo-nearby',
    name: 'Nearby Museum',
    category: 'Museum',
    latitude: 41.89025, longitude: 12.4923,
  );

  test('matches an independently verified name and nearby point', () {
    final selected = GooglePlaceMatchService.chooseVerifiedMatch({
      'id': 'ChIJgoogle',
      'name': 'Colosseum',
      'latitude': 41.8902,
      'longitude': 12.49231,
    }, [colosseum, anotherNearbyName]);
    expect(selected?.id, 'geo-colosseum');
    // Google identifiers attach to independent records, not their metadata.
    final linked = selected!.withGooglePlaceId('ChIJgoogle');
    expect(linked.name, 'Colosseum');
    expect(linked.googlePlaceId, 'ChIJgoogle');
    expect(linked.latitude, 41.8902);
  });

  test('rejects nearby places with different names', () {
    final result = GooglePlaceMatchService.chooseVerifiedMatch({
      'name': 'Different Museum', 'latitude': 41.8902,
      'longitude': 12.4923,
    }, [colosseum]);
    expect(result, isNull);
  });

  test('rejects ambiguous venues with the same name nearby', () {
    const duplicate = ExplorePlace(
      id: 'geo-duplicate',
      name: 'Colosseum',
      category: 'Attraction',
      latitude: 41.89022, longitude: 12.4923,
    );
    final result = GooglePlaceMatchService.chooseVerifiedMatch({
      'name': 'Colosseum',
      'latitude': 41.8902,
      'longitude': 12.4923,
    }, [colosseum, duplicate]);
    expect(result, isNull);
  });
}
