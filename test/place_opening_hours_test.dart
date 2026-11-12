import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/place_opening_hours_label.dart';

void main() {
  final monday = DateTime(2026, 11, 16);
  final sunday = DateTime(2026, 11, 22);

  test('missing opening hours remain unknown', () {
    expect(formatPlaceOpeningHours(null, monday), 'Opening hours unavailable');
  });

  test('regular weekday hours and explicit Sunday closure', () {
    const hours = 'Mo-Sa 09:00-18:00; Su off';
    expect(formatPlaceOpeningHours(hours, monday), 'Open 09:00–18:00');
    expect(formatPlaceOpeningHours(hours, sunday), 'Closed');
  });

  test('multiple daily time ranges', () {
    expect(
      formatPlaceOpeningHours('Mo-Fr 09:00-12:00,14:00-18:00', monday),
      'Open 09:00–12:00,14:00–18:00',
    );
  });

  test('always open and missing day', () {
    expect(formatPlaceOpeningHours('24/7', sunday), 'Open 24 hours');
    expect(formatPlaceOpeningHours('Mo-Fr 09:00-18:00', sunday),
        'Hours not listed for this day');
  });

  test('complex holiday rules do not invent hours', () {
    expect(formatPlaceOpeningHours('Mo-Fr 09:00-18:00; PH off', monday),
        'Hours vary · check venue');
  });
}
