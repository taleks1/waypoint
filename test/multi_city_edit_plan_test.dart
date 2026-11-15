import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/trip_city_schedule.dart';
import 'package:waypoint/features/trips/services/destination_search_service.dart';
import 'package:waypoint/features/trips/services/multi_city_edit_plan.dart';
import 'package:waypoint/features/trips/services/trip_edit_plan.dart';

void main() {
  const rome = Destination(city: 'Rome', country: 'Italy', countryCode: 'IT',
    latitude: 41.9, longitude: 12.5);
  const florence = Destination(city: 'Florence', country: 'Italy', countryCode: 'IT',
    latitude: 43.77, longitude: 11.25);
  final start = DateTime(2027, 6, 10);
  final old = TripCitySchedule.create([rome, florence], [4, 2], 6);
  final next = TripCitySchedule.create([rome, florence], [3, 3], 6);
  CityActivityChange change(int day, {bool visited = false, String time = '',
      String? reservationId, TripCitySchedule? target, DateTime? newStart}) =>
    MultiCityEditPlan.activity(activity: ItineraryActivity(id: 'a', title: 'Visit',
      time: time, description: '', date: TripCitySchedule.dateFor(start, day),
      visited: visited, reservationId: reservationId),
      oldStart: start, oldSchedule: old, oldCities: [rome, florence],
      newStart: newStart ?? start, newSchedule: target ?? next);

  test('shortened Rome stay archives overflow, Florence stays in Florence', () {
    expect(change(4).edit.reason, 'cityStayShortened');
    expect(change(5).edit.date, DateTime(2027, 6, 13));
    expect(change(6).edit.date, DateTime(2027, 6, 14));
    expect(change(2).edit.kind, TripActivityEditKind.keep);
  });
  test('removed city archives flexible visits', () {
    final only = TripCitySchedule.create([florence], [6], 6);
    expect(change(1, target: only).edit.reason, 'cityRemoved');
    expect(change(5, target: only).edit.date, start);
  });
  test('fixed times, visited stops and reservations are not rescheduled', () {
    expect(change(4, time: '10:00').edit.reason, 'fixedTimeOutsideCity');
    expect(change(5, time: '10:00').edit.kind, TripActivityEditKind.keep);
    expect(change(4, visited: true).edit.kind, TripActivityEditKind.keep);
    expect(change(4, reservationId: 'booking').edit.kind, TripActivityEditKind.keep);
  });
  test('changing city order and departure preserves day within city', () {
    final reverse = TripCitySchedule.create([florence, rome], [2, 4], 6);
    expect(change(2, target: reverse, newStart: DateTime(2027, 7, 1)).edit.date,
      DateTime(2027, 7, 4));
  });
  test('legacy coordinates identify city and unknown visits are archived', () {
    CityActivityChange legacy(double? lat, double? lng) => MultiCityEditPlan.activity(
      activity: ItineraryActivity(id: 'legacy', title: 'Visit', time: '',
        description: '', date: start, latitude: lat, longitude: lng),
      oldStart: start, oldSchedule: null, oldCities: [rome, florence],
      newStart: start, newSchedule: next);
    expect(legacy(43.77, 11.25).edit.date, DateTime(2027, 6, 13));
    expect(legacy(null, null).edit.reason, 'cityUnassigned');
  });
}
