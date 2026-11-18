import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/trips/models/ai_itinerary_plan.dart';
import 'package:waypoint/features/trips/models/trip_pace.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';

void main() {
  final start = DateTime(2027, 6, 10);
  final end = DateTime(2027, 6, 11);
  const places = [
    ExplorePlace(id: 'a', name: 'Museum', category: 'Museum', latitude: 41.9, longitude: 12.5),
    ExplorePlace(id: 'b', name: 'Cafe', category: 'Cafe', latitude: 41.91, longitude: 12.51),
    ExplorePlace(id: 'c', name: 'Park', category: 'Park', latitude: 41.92, longitude: 12.52),
    ExplorePlace(id: 'd', name: 'Gallery', category: 'Gallery', latitude: 41.93, longitude: 12.53),
  ];
  final validStops = [
    {'day': 1, 'place': 2},
    {'day': 1, 'place': 1},
    {'day': 2, 'place': 3},
  ];
  List<ItineraryActivity> parse(List<Map<String, int>> stops) => AiItineraryPlan.parse(
    response: {'stops': stops}, candidates: places,
    requiredPlaceIds: {'a'}, startDate: start, endDate: end,
    pace: TripPace.relaxed,
  );

  test('keeps Gemini order and original real place data', () {
    final result = parse(validStops);
    expect(result.map((activity) => activity.placeId), ['b', 'a', 'c']);
    expect(result[0].position, 0);
    expect(result[1].position, 1);
    expect(result[2].date, end);
    expect(result[1].latitude, 41.9);
  });

  test('rejects invented places, duplicate places and out-of-range days', () {
    expect(() => parse([{'day': 1, 'place': 5}]), throwsStateError);
    expect(() => parse([{'day': 1, 'place': 1}, {'day': 2, 'place': 1}]), throwsStateError);
    expect(() => parse([{'day': 3, 'place': 1}]), throwsStateError);
  });

  test('rejects missing required stops and too many stops per day', () {
    expect(() => parse([{'day': 1, 'place': 2}]), throwsStateError);
    expect(() => parse([
      {'day': 1, 'place': 1}, {'day': 1, 'place': 2},
      {'day': 1, 'place': 3}, {'day': 1, 'place': 4},
    ]), throwsStateError);
  });
}
