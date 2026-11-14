import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/travel_search_links.dart';

void main() {
  test('flight search encodes airports, dates, adults and preferences', () {
    final uri = TravelSearchLinks.flights(
      origin: ' skp ', destination: 'ROM', departure: DateTime(2027, 3, 4),
      returnDate: DateTime(2027, 3, 9), adults: 3, cabin: 'business', direct: true,
    );
    expect(uri.scheme, 'https');
    expect(uri.host, 'www.skyscanner.net');
    expect(uri.path, '/transport/flights/skp/rom/270304/270309/');
    expect(uri.queryParameters['adultsv2'], '3');
    expect(uri.queryParameters['rtn'], '1');
    expect(uri.queryParameters['preferdirects'], 'true');
    expect(uri.queryParameters['cabinclass'], 'business');
  });

  test('one-way search does not add an inbound date', () {
    final uri = TravelSearchLinks.flights(
      origin: 'SKP', destination: 'LON', departure: DateTime(2027, 3, 4), adults: 1,
    );
    expect(uri.path, '/transport/flights/skp/lon/270304/');
    expect(uri.queryParameters['rtn'], '0');
  });

  test('hotel search encodes destination, stay dates, guests and rooms', () {
    final uri = TravelSearchLinks.hotels(
      destination: 'Rome, Italy', checkIn: DateTime(2027, 3, 4),
      checkOut: DateTime(2027, 3, 9), adults: 3, rooms: 2,
    );
    expect(uri.host, 'www.booking.com');
    expect(uri.path, '/searchresults.html');
    expect(uri.queryParameters['ss'], 'Rome, Italy');
    expect(uri.queryParameters['checkin'], '2027-03-04');
    expect(uri.queryParameters['checkout'], '2027-03-09');
    expect(uri.queryParameters['group_adults'], '3');
    expect(uri.queryParameters['no_rooms'], '2');
  });

  test('invalid searches are rejected instead of creating incorrect links', () {
    expect(() => TravelSearchLinks.flights(
      origin: 'SKP', destination: 'skp', departure: DateTime(2027, 3, 4), adults: 1,
    ), throwsArgumentError);
    expect(() => TravelSearchLinks.flights(
      origin: 'Skopje', destination: 'ROM', departure: DateTime(2027, 3, 4), adults: 1,
    ), throwsArgumentError);
    expect(() => TravelSearchLinks.hotels(
      destination: 'Rome', checkIn: DateTime(2027, 3, 4),
      checkOut: DateTime(2027, 3, 4), adults: 1, rooms: 1,
    ), throwsArgumentError);
    expect(() => TravelSearchLinks.hotels(
      destination: 'Rome', checkIn: DateTime(2027, 3, 4),
      checkOut: DateTime(2027, 3, 9), adults: 1, rooms: 2,
    ), throwsArgumentError);
  });

  test('common destinations suggest airport codes, unknown cities stay empty', () {
    expect(TravelSearchLinks.suggestedCode('Rome', 'IT'), 'ROM');
    expect(TravelSearchLinks.suggestedCode('Paris', 'US'), '');
    expect(TravelSearchLinks.suggestedCode('Unknown city', null), '');
  });
}
