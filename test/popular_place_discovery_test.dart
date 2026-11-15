import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/trips/services/popular_place_discovery.dart';

ExplorePlace place(String id, String name) => ExplorePlace(id: id, name: name,
  category: 'Attraction', latitude: 41.9, longitude: 12.5);

void main() {
  test('matches independent names and local aliases, not unrelated results', () {
    final colosseum = place('1', 'Colosseo');
    expect(PopularPlaceDiscovery.match([place('2', 'Minor ruin'), colosseum],
      ['Colosseum', 'Colosseo']), colosseum);
    expect(PopularPlaceDiscovery.match([place('2', 'Minor ruin')], ['Colosseum']), isNull);
    expect(PopularPlaceDiscovery.match([place('3', 'Café Roma')], ['Cafe Roma'])?.id, '3');
  });
  test('keeps verified popular places first and removes duplicates', () {
    final popular = place('1', 'Colosseo');
    final minor = place('2', 'Minor ruin');
    expect(PopularPlaceDiscovery.merge([popular], [minor, popular]), [popular, minor]);
  });
}
