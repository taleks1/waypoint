import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/saved/models/saved_place.dart';

void main() {
  test('new saved places retain city, country and map coordinates', () {
    const saved = SavedPlace(id: 'abc', name: 'Pantheon',
      city: 'Rome', country: 'Italy', address: 'Piazza della Rotonda',
      latitude: 41.8986, longitude: 12.4768);
    final parsed = SavedPlace.fromMap(saved.id, saved.toMap());
    expect(parsed.locationLabel, 'Rome, Italy');
    expect(parsed.latitude, 41.8986);
    expect(parsed.longitude, 12.4768);
  });
  test('Google saved item persists only the exempt place reference', () {
    const item = SavedPlace(
      id: 'google_abc123',
      googlePlaceId: 'abc123',
      name: 'Saved place',
      country: '',
    );
    final data = item.toMap();
    expect(data['googlePlaceId'], 'abc123');
    expect(data['imageUrl'], '');
    expect(data['latitude'], isNull);
    expect(data['longitude'], isNull);
    final restored = SavedPlace.fromMap(item.id, data);
    expect(restored.googlePlaceId, 'abc123');
  });

  test('old saved places still render a useful location', () {
    final previous = SavedPlace.fromMap('legacy',
      {'name': 'Colosseum', 'country': 'Italy', 'description': 'Tourism • Rome, Italy'});
    expect(previous.locationLabel, 'Rome, Italy');
    final unknown = SavedPlace.fromMap('unknown', {'name': 'Unknown'});
    expect(unknown.locationLabel, 'Location not available');
  });
}
