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
  test('explicit move changes only selected activity, preserves original IDs and order', () {
    final plan = WholeTripPlan.moveSelected(before, start: start, firstDay: 2,
      lastDay: 5, activityIds: {'museum'}, targetDay: 3);
    expect(plan.stopsOnDay(2).map((stop) => stop.candidate.activity!.id), ['booking']);
    expect(plan.stopsOnDay(3).map((stop) => stop.candidate.activity!.id), ['park', 'museum']);
    expect(plan.changedDays(before, start, 2, 5), [2, 3]);
    expect(plan.removed, isEmpty);
    expect(() => WholeTripPlan.moveSelected(before, start: start, firstDay: 2,
      lastDay: 5, activityIds: {'booking'}, targetDay: 3), throwsStateError);
    expect(() => WholeTripPlan.moveSelected(before, start: start, firstDay: 2,
      lastDay: 5, activityIds: {'museum'}, targetDay: 1), throwsStateError);
  });

  test('new-only assignments retain all existing days and append selected places', () {
    final plan = WholeTripPlan.addSelected(before, [added], start: start,
      firstDay: 2, lastDay: 5, assignments: {'stops': [{'number': 1, 'day': 2}]});
    expect(plan.stopsOnDay(2).map((stop) => stop.candidate.title),
      ['booking', 'museum', 'Cafe']);
    expect(plan.stopsOnDay(3).single.candidate.activity!.id, 'park');
    expect(plan.removed, isEmpty);
    expect(plan.changedDays(before, start, 2, 5), [2]);
    expect(() => WholeTripPlan.addSelected(before, [added], start: start,
      firstDay: 2, lastDay: 5, assignments: {'stops': []}), throwsStateError);
    expect(() => WholeTripPlan.addSelected(before, [added], start: start,
      firstDay: 2, lastDay: 5, assignments: {'stops': [{'number': 1, 'day': 1}]}),
      throwsStateError);
  });

  test('multi-city moves and AI assignments cannot cross city boundaries', () {
    const cities = {2: 'Rome', 3: 'Rome', 4: 'Florence', 5: 'Florence'};
    expect(() => WholeTripPlan.moveSelected(before, start: start, firstDay: 2,
      lastDay: 5, activityIds: {'museum'}, targetDay: 4, dayCities: cities), throwsStateError);
    expect(WholeTripPlan.moveSelected(before, start: start, firstDay: 2,
      lastDay: 5, activityIds: {'museum'}, targetDay: 3, dayCities: cities).movedCount(start), 1);
    expect(() => WholeTripPlan.parse({'stops': [
      {'day': 2, 'number': 1}, {'day': 3, 'number': 3}, {'day': 4, 'number': 2},
    ]}, before, start: start, firstDay: 2, lastDay: 5,
      action: WholeTripAction.reorganize, dayCities: cities), throwsStateError);
    expect(() => WholeTripPlan.addSelected(before, [added], start: start,
      firstDay: 2, lastDay: 5, assignments: {'stops': [{'number': 1, 'day': 4}]},
      allowedDays: {2, 3}), throwsStateError);
  });

  test('rejects duplicate and unknown candidate numbers', () {
    expect(() => parse([(2, 1), (2, 2), (3, 3), (4, 3)], WholeTripAction.reorganize), throwsStateError);
    expect(() => parse([(2, 1), (2, 2), (3, 4)], WholeTripAction.reorganize), throwsStateError);
  });
}
