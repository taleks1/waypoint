import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/accommodation_lookup.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';

void main() {
  ExplorePlace hotel(String id, String name, String address) => ExplorePlace(
    id: id, name: name, category: 'Accommodation',
    latitude: 41.90, longitude: 12.48, address: address,
  );
  test('hotel suggestions require names and are deduplicated', () {
    final matches = AccommodationMatch.fromPlaces([
      hotel('1', 'Gemini Guest House', 'Rome, Italy'),
      hotel('2', 'Gemini Guest House', 'Rome, Italy'),
      hotel('3', 'Gemini Suites Navona', 'Via Zanardelli, Rome'),
      hotel('4', 'Different Hotel', 'Rome, Italy'),
    ], 'GEMINI');
    expect(matches.map((place) => place.name),
      ['Gemini Guest House', 'Gemini Suites Navona']);
    expect(matches.first.address, 'Rome, Italy');
    expect(AccommodationMatch.fromPlaces([hotel('1', 'Gemini', '')], 'ge'), isEmpty);
  });
}
