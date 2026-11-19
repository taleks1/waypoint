import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip.dart';
import 'package:waypoint/features/trips/models/trip_city_schedule.dart';
import 'package:waypoint/features/trips/models/ai_trip_preferences.dart';
import 'package:waypoint/features/trips/services/destination_search_service.dart';

void main() {
  const rome = Destination(city: 'Rome', country: 'Italy', countryCode: 'IT',
    latitude: 41.9, longitude: 12.5);
  const florence = Destination(city: 'Florence', country: 'Italy', countryCode: 'IT',
    latitude: 43.77, longitude: 11.25);
  const venice = Destination(city: 'Venice', country: 'Italy', countryCode: 'IT',
    latitude: 45.44, longitude: 12.33);
  const cities = [rome, florence, venice];
  test('automatic multi-city title uses country names', () {
    expect(Trip.automaticTitle('Rome, Italy', destinations: cities), 'Trip to Italy');
    const paris = Destination(city: 'Paris', country: 'France', countryCode: 'FR',
      latitude: 48.85, longitude: 2.35);
    expect(Trip.automaticTitle('Rome, Italy', destinations: [rome, paris]), 'Trip to Italy & France');
    expect(Trip.automaticTitle('Rome, Italy', city: 'Rome'), 'Trip to Rome');
  });
  test('allocates contiguous inclusive city stays', () {
    final schedule = TripCitySchedule.create(cities, [4, 2, 3], 9);
    expect(schedule.firstDay(1), 5);
    expect(schedule.lastDay(1), 6);
    expect(schedule.destinationForDay(4), rome);
    expect(schedule.destinationForDay(5), florence);
    expect(schedule.destinationForDay(9), venice);
    expect(schedule.destinationForDay(10), isNull);
    expect(schedule.cityIndexForDay(0), isNull);
    expect(schedule.cityIndexForDay(4), 0);
    expect(schedule.cityIndexForDay(5), 1);
    expect(schedule.cityIndexForDay(9), 2);
    expect(schedule.cityIndexForDay(10), isNull);
    expect(schedule.datesForCity(DateTime(2026, 12, 29), 1),
      [DateTime(2027, 1, 2), DateTime(2027, 1, 3)]);
    expect(TripCitySchedule.fromMap(schedule.toMap(), cities, 9)?.days, [4, 2, 3]);
    expect(TripCitySchedule.fromMap(schedule.toMap(), cities.reversed.toList(), 9), isNull);
    expect(TripCitySchedule.fromMap(schedule.toMap(), cities, 8), isNull);
  });
  test('place additions are restricted to the matching city dates', () {
    final schedule = TripCitySchedule.create(cities, [4, 2, 3], 9);
    final key = TripCitySchedule.key(rome);
    expect(schedule.cityIndexForPlace(41.9, 12.5, cityKey: key), 0);
    expect(schedule.allowsPlaceOnDay(4, 41.9, 12.5, cityKey: key), isTrue);
    expect(schedule.allowsPlaceOnDay(5, 41.9, 12.5, cityKey: key), isFalse);
    expect(schedule.cityIndexForPlace(43.77, 11.25, cityKey: key), isNull);
    expect(schedule.cityIndexForPlace(43.77, 11.25), 1);
    expect(schedule.allowsPlaceOnDay(6, 43.77, 11.25), isTrue);
    expect(schedule.cityIndexForPlace(0, 0), isNull);
  });
  test('rejects missing and excessive days', () {
    expect(() => TripCitySchedule.create(cities, [4, 0, 5], 9), throwsStateError);
    expect(() => TripCitySchedule.create(cities, [4, 2, 2], 9), throwsStateError);
    expect(TripCitySchedule.balanced(3, 10), [4, 3, 3]);
  });
  test('AI preferences keep ordered destinations when budget changes', () {
    final p = AiTripPreferences.fromJson({'destinations': ['Rome, Italy', 'Florence, Italy', 'Venice, Italy'],
      'durationDays': 9, 'budget': 1800, 'currency': 'EUR'});
    expect(p.destination, 'Rome, Italy');
    expect(p.withoutBudget().requestedDestinations, p.requestedDestinations);
    expect(p.withBudgetCurrency('USD').requestedDestinations, p.requestedDestinations);
  });
}
