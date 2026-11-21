import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/static_trip_city_covers.dart';

void main() {
  test('all six requested trip cities use bundled, named photos', () {
    final expected = <(String, String, String)>[
      ('Rome', 'Italy', 'rome.jpg'),
      ('Venice', 'Italy', 'venice.jpg'),
      ('Firenze', 'Italia', 'florence.jpg'),
      ('Paris', 'France', 'paris.jpg'),
      ('Barcelona', 'Spain', 'barcelona.jpg'),
      ('New York City', 'United States', 'new_york.jpg'),
    ];
    for (final (city, country, file) in expected) {
      expect(staticTripCityCover(city, country)?.assetPath,
        'assets/city_covers/$file');
    }
  });

  test('other destinations and similarly named cities remain dynamic', () {
    expect(staticTripCityCover('Milan', 'Italy'), isNull);
    expect(staticTripCityCover('Tokyo', 'Japan'), isNull);
    expect(staticTripCityCover('Paris', 'United States'), isNull);
    expect(staticTripCityCover('Rome', 'Georgia'), isNull);
    expect(staticTripCityCover('Venice', 'United States'), isNull);
  });
}
