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
