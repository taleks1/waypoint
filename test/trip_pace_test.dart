import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip_pace.dart';

void main() {
  test('pace controls daily and total recommendations', () {
    expect(TripPace.relaxed.placesPerDay, 3);
    expect(TripPace.balanced.placesPerDay, 5);
    expect(TripPace.intensive.placesPerDay, 9);
    expect(TripPace.relaxed.placeLimit(5), 15);
    expect(TripPace.balanced.placeLimit(5), 25);
    expect(TripPace.intensive.placeLimit(5), 45);
    expect(TripPace.intensive.placeLimit(7), 63);
    expect(TripPace.intensive.placeLimit(60), 450);
    expect(TripPace.relaxed.placeLimit(1), 3);
    expect(TripPace.intensive.label, 'Packed');
    expect(TripPace.fromName('relaxed'), TripPace.relaxed);
    expect(TripPace.fromName('intensive'), TripPace.intensive);
    expect(TripPace.fromName('packed'), TripPace.intensive);
    expect(TripPace.fromName(null), TripPace.balanced);
  });
}
