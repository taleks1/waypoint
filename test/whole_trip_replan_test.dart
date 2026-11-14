import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/replan_order.dart';
import 'package:waypoint/features/trips/models/whole_trip_replan.dart';

void main() {
  final start = DateTime(2027, 6, 10);
  ReplanCandidate existing(String id, int day, {bool locked = false, int position = 0}) =>
    ReplanCandidate.existing(ItineraryActivity(id: id, title: id,
      time: locked ? '10:00' : '', description: '', position: position,
      date: WholeTripPlan.dateFor(start, day), placeId: id), locked: locked);
  final before = [existing('booking', 2, locked: true), existing('museum', 2, position: 1),
    existing('park', 3)];
  const added = ReplanCandidate.newPlace(ExplorePlace(id: 'cafe', name: 'Cafe',
    category: 'Cafe', latitude: 1, longitude: 2));
  WholeTripPlan parse(List<(int, int)> stops, WholeTripAction action,
      {List<ReplanCandidate>? candidates}) => WholeTripPlan.parse({
        'stops': [for (final stop in stops) {'day': stop.$1, 'number': stop.$2}],
      }, candidates ?? before, start: start, firstDay: 2, lastDay: 5, action: action);

  test('redistribution preserves IDs and detects both affected days', () {
    final plan = parse([(2, 1), (3, 3), (4, 2)], WholeTripAction.reorganize);
    expect(plan.movedCount(start), 1);
    expect(plan.changedDays(before, start, 2, 5), [2, 4]);
    expect(plan.stopsOnDay(4).single.candidate.activity!.id, 'museum');
    expect(plan.removed, isEmpty);
  });
  test('no changes when original day order is retained', () {
    final plan = parse([(2, 1), (2, 2), (3, 3)], WholeTripAction.reorganize);
    expect(plan.changedDays(before, start, 2, 5), isEmpty);
  });
  test('rejects moving, dropping protected activities or past days', () {
    expect(() => parse([(3, 1), (3, 2), (3, 3)], WholeTripAction.reorganize), throwsStateError);
    expect(() => parse([(2, 2), (3, 3)], WholeTripAction.relax), throwsStateError);
    expect(() => parse([(1, 2), (2, 1), (3, 3)], WholeTripAction.reorganize), throwsStateError);
  });
  test('add retains all existing and selected places', () {
    final candidates = [...before, added];
    final plan = parse([(2, 1), (2, 2), (3, 3), (4, 4)], WholeTripAction.add, candidates: candidates);
    expect(plan.addedCount, 1);
    expect(plan.removed, isEmpty);
    expect(() => parse([(2, 1), (3, 3), (4, 4)], WholeTripAction.add, candidates: candidates), throwsStateError);
    expect(() => parse([(2, 1), (2, 2), (3, 3)], WholeTripAction.add, candidates: candidates), throwsStateError);
    expect(() => parse([(2, 1), (3, 3), (4, 2), (4, 4)], WholeTripAction.add, candidates: candidates), throwsStateError);
    expect(() => parse([(2, 2), (2, 1), (3, 3), (4, 4)], WholeTripAction.add, candidates: candidates), throwsStateError);
  });
  test('only relax may omit flexible activities', () {
    expect(parse([(2, 1), (3, 3)], WholeTripAction.relax).removed.single.activity!.id, 'museum');
    expect(() => parse([(2, 1), (3, 3)], WholeTripAction.reorganize), throwsStateError);
  });
  test('rejects duplicate and unknown candidate numbers', () {
    expect(() => parse([(2, 1), (2, 2), (3, 3), (4, 3)], WholeTripAction.reorganize), throwsStateError);
    expect(() => parse([(2, 1), (2, 2), (3, 4)], WholeTripAction.reorganize), throwsStateError);
  });
}
