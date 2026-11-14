import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/trip_exchange_rates.dart';

void main() {
  const rates = TripExchangeRates({'EUR': 1, 'MKD': 61.5, 'USD': 1.2});
  test('converts original costs into the selected budget currency', () {
    expect(rates.convert(200, 'MKD', 'EUR'), closeTo(3.252, .001));
    expect(rates.convert(615, 'MKD', 'EUR'), 10);
    expect(rates.convert(100, 'EUR', 'USD'), 120);
    expect(rates.convert(120, 'USD', 'MKD'), closeTo(6150, .001));
  });
  test('same currency works without a reference rate', () {
    expect(rates.convert(100, 'XYZ', 'XYZ'), 100);
    expect(rates.convert(100, 'XYZ', 'EUR'), isNull);
  });
  test('parses only positive finite rates', () {
    final parsed = TripExchangeRates.fromJson({
      'result': 'success', 'base_code': 'EUR',
      'rates': {'MKD': 61.5, 'XYZ': 0, 'ABC': 'bad'},
    });
    expect(parsed.convert(615, 'MKD', 'EUR'), 10);
    expect(parsed.convert(1, 'XYZ', 'EUR'), isNull);
  });
}
