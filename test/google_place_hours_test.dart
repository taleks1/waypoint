import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/services/google_top_places_service.dart';

void main() {
  test('Google hours are selected by weekday name, not array position', () {
    final hours = GooglePlaceHours.fromJson({
      'weekdays': ['Sunday: Closed', 'Monday: 9:00 AM – 6:00 PM'],
    });
    expect(hours.forDate(DateTime(2026, 11, 16)), '9:00 AM – 6:00 PM');
    expect(hours.forDate(DateTime(2026, 11, 22)), 'Closed');
    expect(hours.forDate(DateTime(2026, 11, 17)), isNull);
  });

  test('abbreviated weekdays and business closures are supported', () {
    final hours = GooglePlaceHours.fromJson({
      'weekdays': ['Sun: Open 24 hours'],
    });
    expect(hours.forDate(DateTime(2026, 11, 22)), 'Open 24 hours');
    final closed = GooglePlaceHours.fromJson({
      'businessStatus': 'CLOSED_TEMPORARILY',
    });
    expect(closed.forDate(DateTime(2026, 11, 22)), 'Temporarily closed');
  });
}
