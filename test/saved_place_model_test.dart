import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/saved/models/saved_place.dart';

void main() {
  test('saved Google identity survives a different Firestore document key', () {
    final saved = SavedPlace.fromMap('old-key', {
      'name': 'Saved place', 'googlePlaceId': 'ChIJ123', 'country': '',
    });
    expect(saved.matchesIdentity(placeId: 'google_ChIJ123',
      googleId: 'ChIJ123'), isTrue);
    expect(saved.matchesIdentity(placeId: 'google_ChIJ456',
      googleId: 'ChIJ456'), isFalse);
    expect(saved.matchesIdentity(placeId: 'old-key'), isTrue);
  });

  test('legacy Google keys and provider IDs identify the same saved place', () {
    const legacy = SavedPlace(id: 'google_ChIJ123', name: 'Saved place', country: '');
    const raw = SavedPlace(id: 'ChIJ123', name: 'Saved place', country: '');
    expect(legacy.matchesIdentity(placeId: 'geo-1', googleId: 'ChIJ123'), isTrue);
    expect(raw.matchesIdentity(placeId: 'google_ChIJ123', googleId: 'ChIJ123'), isTrue);
    expect(raw.matchesIdentity(placeId: 'geo-2', googleId: ''), isFalse);
  });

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

  test('saved place search matches name, city, country and live Google data', () {
    const known = SavedPlace(
      id: 'rome-pantheon', name: 'Pantheon',
      city: 'Rome', country: 'Italy');
    expect(known.matchesQuery('pantheon'), isTrue);
    expect(known.matchesQuery('ROME'), isTrue);
    expect(known.matchesQuery(' italy '), isTrue);
    expect(known.matchesQuery('Spain'), isFalse);
    expect(known.matchesQuery(''), isTrue);

    const google = SavedPlace(
      id: 'google-place', name: 'Saved place',
      googlePlaceId: 'ChIJlive', country: '');
    expect(google.matchesQuery('sagrada'), isFalse);
    expect(google.matchesQuery('sagrada',
      liveName: 'Sagrada Familia, Barcelona, Spain'), isTrue);
    expect(google.matchesQuery('Barcelona',
      liveAddress: 'Barcelona, Spain'), isTrue);
  });

  test('old saved places still render a useful location', () {
    final previous = SavedPlace.fromMap('legacy',
      {'name': 'Colosseum', 'country': 'Italy', 'description': 'Tourism • Rome, Italy'});
    expect(previous.locationLabel, 'Rome, Italy');
    final unknown = SavedPlace.fromMap('unknown', {'name': 'Unknown'});
    expect(unknown.locationLabel, 'Location not available');
  });
}
