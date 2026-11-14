import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/airport_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('worldwide airport catalogue loads and supports names, cities and codes', () async {
    final catalog = await AirportCatalog.load();
    expect(catalog.entries.length, greaterThan(9000));
    expect(catalog.byCode('VRN')?.name, contains('Verona'));
    expect(catalog.byCode('SKP')?.countryCode, 'MK');
    expect(catalog.search('Paris').any((entry) => entry.code == 'CDG'), isTrue);
    expect(catalog.search('New York').any((entry) => entry.code == 'JFK'), isTrue);
    expect(catalog.search('Japan').any((entry) => entry.code == 'NRT'), isTrue);
    expect(catalog.search('verona').any((entry) => entry.code == 'VRN'), isTrue);
    expect(catalog.suggest('Verona', 'IT')?.code, 'VRN');
    expect(catalog.suggest('Paris', 'FR')?.code, 'PAR');
    expect(catalog.search('London', citiesOnly: true).every((entry) => entry.metropolitan), isTrue);
    expect(catalog.search('VRN').first.code, 'VRN');
  });
}
