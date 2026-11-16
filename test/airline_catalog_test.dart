import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/airline_catalog.dart';

void main() {
  test('airline code and name search are offline and case insensitive', () {
    expect(AirlineCatalog.search('w6').first.name, 'Wizz Air');
    expect(AirlineCatalog.search('Ryanair').first.code, 'FR');
    expect(AirlineCatalog.search('klm').first.code, 'KL');
    expect(AirlineCatalog.search('zz_not_an_airline'), isEmpty);
  });
  test('numeric flight numbers are prefixed after a carrier is selected', () {
    const wizz = AirlineEntry('W6', 'Wizz Air');
    expect(AirlineCatalog.numberFor(wizz, '1234'), 'W6 1234');
    expect(AirlineCatalog.numberFor(wizz, 'FR 1234'), 'FR 1234');
    expect(AirlineCatalog.numberFor(wizz, ''), '');
    expect(AirlineCatalog.numberFor(const AirlineEntry('', 'Other'), '1234'), '1234');
  });
}
