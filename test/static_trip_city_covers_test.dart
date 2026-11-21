import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/static_trip_city_covers.dart';

void main() {
  test('six requested trip cities use stable covers', () {
    expect(staticTripCityCover('Rome', 'Italy')?.assetPath,
      'assets/city_covers/rome.jpg');
    expect(staticTripCityCover('Paris', 'France')?.assetPath,
      'assets/city_covers/paris.jpg');
    expect(staticTripCityCover('Barcelona', 'Spain')?.assetPath,
      'assets/city_covers/barcelona.jpg');
    expect(staticTripCityCover('New York City', 'United States')?.assetPath,
      'assets/city_covers/new_york.jpg');
    expect(staticTripCityCover('Firenze', 'Italy')?.imageUrl,
      contains('Florence%2C_Italy'));
    expect(staticTripCityCover('Firenze', 'Italy')?.assetPath,
      'assets/city_covers/florence.jpg');
    expect(staticTripCityCover('Venezia', 'Italia')?.imageUrl,
      contains('Grand_Canal'));
    expect(staticTripCityCover('Venezia', 'Italia')?.assetPath,
      'assets/city_covers/venice.jpg');
  });

  test('other destinations and similarly named cities remain dynamic', () {
    expect(staticTripCityCover('Milan', 'Italy'), isNull);
    expect(staticTripCityCover('Tokyo', 'Japan'), isNull);
    expect(staticTripCityCover('Paris', 'United States'), isNull);
    expect(staticTripCityCover('Rome', 'Georgia'), isNull);
    expect(staticTripCityCover('Venice', 'United States'), isNull);
  });
}
