import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip.dart';

void main() {
  Map<String, dynamic> tripData() => {
    'userId': 'owner',
    'destination': 'Paris, France',
    'city': 'Paris',
    'startDate': Timestamp.fromDate(DateTime(2026, 7, 1)),
    'endDate': Timestamp.fromDate(DateTime(2026, 7, 5)),
    'travelers': 2,
    'interests': <String>[],
  };

  test('existing trip without a title keeps its destination-based name', () {
    final trip = Trip.fromMap('trip', tripData());
    expect(trip.displayTitle, 'Trip to Paris');
    expect(trip.hasCustomTitle, isFalse);
  });

  test('custom title is independent from destination and persists in map', () {
    final trip = Trip.fromMap('trip', {
      ...tripData(),
      'title': 'Summer trip with friends',
    });
    expect(trip.displayTitle, 'Summer trip with friends');
    expect(trip.hasCustomTitle, isTrue);
    expect(trip.destination, 'Paris, France');
    expect(trip.city, 'Paris');
    expect(trip.toMap()['title'], 'Summer trip with friends');
  });
  test('automatic name follows a changed destination', () {
    final oldTitle = Trip.automaticTitle('Paris, France', city: 'Paris');
    final nextTitle = Trip.automaticTitle('Rome, Italy', city: 'Rome');
    expect(Trip.titleAfterDestinationChange(
      currentTitle: oldTitle,
      previousAutomaticTitle: oldTitle,
      nextAutomaticTitle: nextTitle,
    ), 'Trip to Rome');
    expect(Trip.customTitleFor(nextTitle, nextTitle), isNull);
  });

  test('a manually edited name survives destination changes', () {
    expect(Trip.titleAfterDestinationChange(
      currentTitle: 'Summer with friends',
      previousAutomaticTitle: 'Trip to Paris',
      nextAutomaticTitle: 'Trip to Rome',
    ), 'Summer with friends');
    expect(Trip.customTitleFor('  Summer with friends  ', 'Trip to Rome'),
        'Summer with friends');
  });

  test('entering the default name restores automatic naming', () {
    expect(Trip.customTitleFor(' Trip to Rome ', 'Trip to Rome'), isNull);
    expect(Trip.titleAfterDestinationChange(
      currentTitle: 'Trip to Rome',
      previousAutomaticTitle: 'Trip to Rome',
      nextAutomaticTitle: 'Trip to Verona',
    ), 'Trip to Verona');
  });
}
