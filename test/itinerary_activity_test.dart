import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';

void main() {
  final date = DateTime(2026, 11, 19);
  Map<String, dynamic> legacy(String time) => {
    'title': 'Place',
    'time': time,
    'date': Timestamp.fromDate(date),
  };

  test('Google-only activity stores Place ID but not fetched content', () {
    final activity = ItineraryActivity(
      id: 'google', title: 'Google place',
      time: '', date: date, description: '', googlePlaceId: 'ChIJ123',
    );
    final stored = activity.toMap();
    expect(stored['googlePlaceId'], 'ChIJ123');
    expect(stored['latitude'], isNull);
    expect(stored['imageUrl'], isNull);
    expect(ItineraryActivity.fromMap('google', stored).googlePlaceId,
      'ChIJ123');
  });

  test('legacy automatic times become order only', () {
    final first = ItineraryActivity.fromMap('a', legacy('09:00'));
    final second = ItineraryActivity.fromMap('b', legacy('10:15'));
    expect(first.time, isEmpty);
    expect(second.time, isEmpty);
    expect(ItineraryActivity.compareOrder(first, second), lessThan(0));
  });

  test('manual time is independent of stop position', () {
    final activity = ItineraryActivity(
      id: 'a',
      title: 'Museum',
      time: '14:30',
      position: 2,
      description: '',
      date: date,
    );
    final restored = ItineraryActivity.fromMap('a', activity.toMap());
    expect(restored.time, '14:30');
    expect(restored.position, 2);
    expect(restored.toMap()['hasManualTime'], isTrue);
  });

  test('timed reservations are inserted among scheduled stops without changing the route', () {
    ItineraryActivity stop(String id, int position, String time, {bool booking = false}) =>
        ItineraryActivity(id: id, title: id, time: time, position: position,
          description: '', date: date, reservationId: booking ? id : null);
    final first = stop('museum', 0, '10:00');
    final second = stop('park', 1, '');
    final third = stop('dinner', 2, '19:00');
    final flight = stop('flight', 3, '06:30', booking: true);
    final hotel = stop('hotel', 4, '14:00', booking: true);
    final night = stop('night', 5, '21:00', booking: true);
    expect(ItineraryActivity.orderForDay([first, second, third, flight, hotel, night])
      .map((a) => a.id), ['flight', 'museum', 'park', 'hotel', 'dinner', 'night']);
    expect(ItineraryActivity.orderForDay([second, hotel, flight]).map((a) => a.id),
      ['flight', 'hotel', 'park']);
  });

  test('untimed activities preserve their explicit order', () {
    final first = ItineraryActivity.fromMap('z', {
      ...legacy(''),
      'position': 0,
      'hasManualTime': false,
    });
    final second = ItineraryActivity.fromMap('a', {
      ...legacy(''),
      'position': 1,
      'hasManualTime': false,
    });
    expect(ItineraryActivity.compareOrder(first, second), lessThan(0));
    expect(first.toMap()['hasManualTime'], isFalse);
  });
}
