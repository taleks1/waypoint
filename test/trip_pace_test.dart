import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip_pace.dart';

void main() {
  test('pace controls daily and total recommendations', () {
    expect(TripPace.relaxed.placeLimit(5), 10);
    expect(TripPace.balanced.placeLimit(5), 20);
    expect(TripPace.intensive.placeLimit(5), 25);
    expect(TripPace.intensive.placeLimit(60), 60);
    expect(TripPace.relaxed.placeLimit(1), 2);
    expect(TripPace.fromName('relaxed'), TripPace.relaxed);
    expect(TripPace.fromName(null), TripPace.balanced);
  });
}
