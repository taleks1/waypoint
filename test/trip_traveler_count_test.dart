import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:waypoint/features/trips/models/trip.dart';

Trip tripWith(int planned, {List<String> ids = const [], Map<String, dynamic> members = const {}}) =>
    Trip(id: 'trip', userId: 'owner', destination: 'Paris',
      startDate: DateTime(2026, 12, 1), endDate: DateTime(2026, 12, 5),
      travelers: planned, interests: const [], collaboratorIds: ids, collaborators: members);

void main() {
  test('plan for two can become solo when no tripmate is joined', () {
    final originally = tripWith(2);
    expect(originally.acceptedTravelerCount, 1);
    final revised = Trip.fromMap(originally.id,
        {...originally.toMap(), 'travelers': 1});
    expect(revised.travelers, 1);
    expect(revised.effectiveTravelers, 1);
  });

  test('accepted tripmate keeps minimum at two until membership changes', () {
    final shared = tripWith(2, ids: ['friend']);
    expect(shared.acceptedTravelerCount, 2);
    expect(shared.effectiveTravelers, 2);
  });

  test('planned travelers remain when fewer account members have joined', () {
    final trip = tripWith(5, ids: ['friend']);
    expect(trip.acceptedTravelerCount, 2);
    expect(trip.effectiveTravelers, 5);
    expect(trip.travelers, 5);
  });
  test('display grows when accepted account members exceed the plan', () {
    final trip = tripWith(2, ids: ['a', 'b', 'c', 'd']);
    expect(trip.effectiveTravelers, 5);
    expect(trip.travelers, 2);
  });
  test('owner and duplicate account ids count once; legacy map is included', () {
    final trip = tripWith(1, ids: ['owner', 'a', 'a'], members: {'a': {}, 'b': {}});
    expect(trip.acceptedTravelerCount, 3);
    expect(trip.effectiveTravelers, 3);
  });

  test('legacy edit retains city-based title and recovers matching destination metadata', () {
    final trip = Trip.fromMap('trip', {
      'userId': 'owner', 'destination': 'Paris, France',
      'startDate': Timestamp.fromDate(DateTime(2026, 12, 1)),
      'endDate': Timestamp.fromDate(DateTime(2026, 12, 5)),
      'travelers': 2, 'city': null, 'latitude': null,
      'destinations': [
        {'city': 'Paris', 'country': 'France', 'countryCode': 'FR',
          'latitude': 48.8566, 'longitude': 2.3522},
      ],
    });
    expect(trip.displayTitle, 'Trip to Paris');
    expect(trip.city, 'Paris');
    expect(trip.latitude, 48.8566);
    expect(trip.durationInDays, 5);
  });


  test('custom trip title remains independent of the destination', () {
    final trip = Trip(id: 'trip', userId: 'owner', destination: 'Paris, France',
      title: 'Summer with friends', startDate: DateTime(2026, 12, 1),
      endDate: DateTime(2026, 12, 5), travelers: 2, interests: const []);
    expect(trip.displayTitle, 'Summer with friends');
    expect(tripWith(2).displayTitle, 'Trip to Paris');
  });

}
