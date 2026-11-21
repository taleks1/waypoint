import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/static_trip_city_covers.dart';

void main() {
  test('all eleven bundled destination photos are available for trip covers', () {
    final expected = <(String, String, String)>[
      ('Rome', 'Italy', 'rome.jpg'),
      ('Venice', 'Italy', 'venice.jpg'),
      ('Firenze', 'Italia', 'florence.jpg'),
      ('Paris', 'France', 'paris.jpg'),
      ('Barcelona', 'Spain', 'barcelona.jpg'),
      ('New York City', 'United States', 'new_york.jpg'),
      ('Santorini', 'Greece', '1.jpg'),
      ('Tokyo', 'Japan', '66.jpg'),
      ('London', 'United Kingdom', '8.jpg'),
      ('Amsterdam', 'Netherlands', '7.jpg'),
      ('Dubai', 'United Arab Emirates', '9.jpg'),
    ];
    for (final (city, country, file) in expected) {
      final source = ['1.jpg', '66.jpg', '8.jpg', '7.jpg', '9.jpg'].contains(file)
          ? 'assets/images'
          : 'assets/city_covers';
      expect(staticTripCityCover(city, country)?.assetPath,
        '$source/$file');
    }
  });

  test('country code matching supports translated country names', () {
    expect(staticTripCityCover('Roma', 'Italie', countryCode: 'IT')?.assetPath,
      'assets/city_covers/rome.jpg');
    expect(staticTripCityCover('London', 'Royaume-Uni', countryCode: 'GB')?.assetPath,
      'assets/images/8.jpg');
    expect(staticTripCityCover('Paris', 'United States', countryCode: 'US'), isNull);
    expect(staticTripCityCover('Skopje', 'North Macedonia', countryCode: 'MK'), isNull);
  });

  test('other destinations and similarly named cities remain dynamic', () {
    expect(staticTripCityCover('Milan', 'Italy'), isNull);
    expect(staticTripCityCover('Skopje', 'North Macedonia'), isNull);
    expect(staticTripCityCover('Paris', 'United States'), isNull);
    expect(staticTripCityCover('Rome', 'Georgia'), isNull);
    expect(staticTripCityCover('Venice', 'United States'), isNull);
  });
}
