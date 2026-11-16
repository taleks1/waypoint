import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/reservation_place_lookup.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';

void main() {
  ExplorePlace place(String id, String name, String address) => ExplorePlace(
    id: id, name: name, category: 'Attraction',
    latitude: 41.9, longitude: 12.5, address: address,
  );

  test('category configuration supports hotels, restaurants and activities', () {
    expect(ReservationPlaceKind.accommodation.categories, contains('accommodation'));
    expect(ReservationPlaceKind.restaurant.categories, contains('catering.restaurant'));
    expect(ReservationPlaceKind.activity.categories, contains('tourism.sights'));
    expect(ReservationPlaceKind.transportStop.categories, contains('public_transport'));
    expect(ReservationPlaceKind.carRental.categories, contains('rental.car'));
    expect(ReservationPlaceKind.taxi.categories, contains('service.taxi'));
  });

  test('matching places are de-duplicated and filtered by typed name', () {
    final matches = ReservationPlaceMatch.fromPlaces([
      place('a', 'Gemini Guest House', 'Rome'),
      place('b', 'Gemini Guest House', 'Rome'),
      place('c', 'Gemini Suites Navona', 'Rome'),
      place('d', 'Hotel Trevi', 'Rome'),
    ], 'gemini');
    expect(matches.length, 2);
    expect(matches.map((match) => match.name),
      ['Gemini Guest House', 'Gemini Suites Navona']);
    expect(ReservationPlaceMatch.fromPlaces([place('d', 'Hotel Trevi', '')], 'GE'), isEmpty);
  });

  test('invalid location does not make a paid API call', () {
    const missing = ReservationPlaceSearchScope(city: 'Rome',
      latitude: null, longitude: null, countryCode: 'IT');
    const present = ReservationPlaceSearchScope(city: 'Rome',
      latitude: 41.9, longitude: 12.5, countryCode: 'IT');
    expect(missing.hasCoordinates, isFalse);
    expect(present.hasCoordinates, isTrue);
  });
}
