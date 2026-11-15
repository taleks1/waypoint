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

  test('started trip permits future changes without removing elapsed days', () {
    const venice = Destination(city: 'Venice', country: 'Italy', countryCode: 'IT',
      latitude: 45.44, longitude: 12.33);
    final end = DateTime(2027, 6, 15);
    final today = DateTime(2027, 6, 11);
    final replacement = TripCitySchedule.create([rome, venice], [4, 2], 6);
    expect(MultiCityEditPlan.canReplaceCity(old, start, end, 0, now: today), isFalse);
    expect(MultiCityEditPlan.canReplaceCity(old, start, end, 1, now: today), isTrue);
    void validate(TripCitySchedule target) => MultiCityEditPlan.validateRouteEdit(
      oldStart: start, oldEnd: end, oldSchedule: old, newStart: start,
      newEnd: end, newSchedule: target, now: today);
    expect(() => validate(replacement), returnsNormally);
    expect(() => validate(next), returnsNormally);
    expect(MultiCityEditPlan.minimumStayDays(old, start, 0, now: today), 2);
    expect(() => validate(TripCitySchedule.create([rome, florence], [2, 4], 6)), returnsNormally);
    expect(() => validate(TripCitySchedule.create([rome, florence], [5, 1], 6)), returnsNormally);
    expect(() => validate(TripCitySchedule.create([rome, florence], [1, 5], 6)), throwsStateError);
    expect(() => validate(TripCitySchedule.create([venice, florence], [4, 2], 6)), throwsStateError);
  });
  test('day three can shorten current stay, extend next or insert a city', () {
    const milan = Destination(city: 'Milan', country: 'Italy', countryCode: 'IT',
      latitude: 45.46, longitude: 9.19);
    final original = TripCitySchedule.create([rome, florence], [5, 6], 11);
    final today = TripCitySchedule.dateFor(start, 3);
    final end = TripCitySchedule.dateFor(start, 11);
    final extended = TripCitySchedule.create([rome, florence], [3, 8], 11);
    final inserted = TripCitySchedule.create([rome, milan, florence], [3, 2, 6], 11);
    void validate(TripCitySchedule target) => MultiCityEditPlan.validateRouteEdit(
      oldStart: start, oldEnd: end, oldSchedule: original, newStart: start,
      newEnd: end, newSchedule: target, now: today);
    expect(() => validate(extended), returnsNormally);
    expect(() => validate(inserted), returnsNormally);
    expect(() => validate(TripCitySchedule.create([rome, florence], [2, 9], 11)), throwsStateError);
    expect(MultiCityEditPlan.addedDays(oldSchedule: original, oldCities: [rome, florence],
      newSchedule: extended, cityIndex: 1, newStart: start, oldTotalDays: 11, now: today), [10, 11]);
    expect(MultiCityEditPlan.addedDays(oldSchedule: original, oldCities: [rome, florence],
      newSchedule: inserted, cityIndex: 1, newStart: start, oldTotalDays: 11, now: today), [4, 5]);
    expect(MultiCityEditPlan.addedDays(oldSchedule: original, oldCities: [rome, florence],
      newSchedule: inserted, cityIndex: 2, newStart: start, oldTotalDays: 11, now: today), isEmpty);
  });
  test('ongoing trip can extend return date and allocate the extra days', () {
    final today = TripCitySchedule.dateFor(start, 2);
    final oldEnd = TripCitySchedule.dateFor(start, 6);
    final newEnd = TripCitySchedule.dateFor(start, 8);
    final extended = TripCitySchedule.create([rome, florence], [5, 3], 8);
    void validate(TripCitySchedule target, DateTime end, {DateTime? departure}) =>
      MultiCityEditPlan.validateRouteEdit(oldStart: start, oldEnd: oldEnd,
        oldSchedule: old, newStart: departure ?? start, newEnd: end,
        newSchedule: target, now: today);
    expect(() => validate(extended, newEnd), returnsNormally);
    expect(MultiCityEditPlan.addedDays(oldSchedule: old, oldCities: old.destinations,
      newSchedule: extended, cityIndex: 0, newStart: start, oldTotalDays: 6, now: today), [5]);
    expect(MultiCityEditPlan.addedDays(oldSchedule: old, oldCities: old.destinations,
      newSchedule: extended, cityIndex: 1, newStart: start, oldTotalDays: 6, now: today), [8]);
    expect(() => validate(TripCitySchedule.create([rome, florence], [3, 2], 5),
      TripCitySchedule.dateFor(start, 5)), throwsStateError);
    expect(() => validate(extended, newEnd, departure: TripCitySchedule.dateFor(start, 2)), throwsStateError);
  });
  test('completed city and current day are preserved', () {
    const milan = Destination(city: 'Milan', country: 'Italy', countryCode: 'IT',
      latitude: 45.46, longitude: 9.19);
    final original = TripCitySchedule.create([rome, florence, milan], [2, 4, 3], 9);
    final today = TripCitySchedule.dateFor(start, 4);
    final end = TripCitySchedule.dateFor(start, 9);
    final revised = TripCitySchedule.create([rome, florence, milan], [2, 2, 5], 9);
    void validate(TripCitySchedule target) => MultiCityEditPlan.validateRouteEdit(
      oldStart: start, oldEnd: end, oldSchedule: original, newStart: start,
      newEnd: end, newSchedule: target, now: today);
    expect(() => validate(revised), returnsNormally);
    expect(MultiCityEditPlan.minimumStayDays(original, start, 0, now: today), 2);
    expect(MultiCityEditPlan.minimumStayDays(original, start, 1, now: today), 2);
    expect(MultiCityEditPlan.minimumStayDays(original, start, 2, now: today), 1);
    expect(() => validate(TripCitySchedule.create([rome, florence, milan], [1, 3, 5], 9)),
      throwsStateError);
    final visit = ItineraryActivity(id: 'today', title: 'Visit', time: '',
      description: '', date: today);
    final change = MultiCityEditPlan.activity(activity: visit, oldStart: start,
      oldSchedule: original, oldCities: original.destinations, newStart: start,
      newSchedule: revised, preserveBefore: TripCitySchedule.dateFor(start, 5));
    expect(change.edit.kind, TripActivityEditKind.keep);
  });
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
