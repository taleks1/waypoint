import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/models/explore_place.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/replan_order.dart';

void main() {
  final day = DateTime(2027, 6, 10);
  final locked = ItineraryActivity(id: 'booking', title: 'Booking',
    time: '10:00', description: '', date: day, reservationId: 'r');
  final flexible = ItineraryActivity(id: 'museum', title: 'Museum',
    time: '', description: '', date: day, placeId: 'm');
  final visited = ItineraryActivity(id: 'visited', title: 'Visited',
    time: '', description: '', date: day, placeId: 'v', visited: true);
  final candidates = [
    ReplanCandidate.existing(locked, locked: ReplanCandidate.isProtected(locked)),
    ReplanCandidate.existing(flexible),
    ReplanCandidate.existing(visited, locked: ReplanCandidate.isProtected(visited)),
    const ReplanCandidate.newPlace(ExplorePlace(id: 'c', name: 'Cafe',
      category: 'Cafe', latitude: 1, longitude: 2)),
  ];

  ReplanOrder parse(List<int> order, {int max = 4}) =>
      ReplanOrder.parse({'order': order}, candidates, maxStops: max);

  test('preview preserves original identity, archives omitted stops and adds real places', () {
    final plan = parse([1, 4, 3]);
    expect(plan.ordered.first.activity!.id, 'booking');
    expect(plan.ordered[1].place!.id, 'c');
    expect(plan.removed.single.activity!.id, 'museum');
  });
  test('rejects dropping or reordering protected stops', () {
    expect(() => parse([2, 3]), throwsStateError);
    expect(() => parse([3, 1]), throwsStateError);
  });
  test('rejects unknown and repeated candidates and excessive stops', () {
    expect(() => parse([1, 5, 3]), throwsStateError);
    expect(() => parse([1, 2, 2, 3]), throwsStateError);
    expect(() => parse([1, 2, 3], max: 2), throwsStateError);
  });
  test('replace must change only the selected stop in its original slot', () {
    final before = candidates.take(3).toList();
    final valid = parse([1, 4, 3]);
    expect(() => valid.validateAction(ReplanAction.replace, before,
      replacementId: 'museum'), returnsNormally);
    expect(() => parse([1, 2, 3]).validateAction(ReplanAction.replace, before,
      replacementId: 'museum'), throwsStateError);
    expect(() => parse([4, 1, 3]).validateAction(ReplanAction.replace, before,
      replacementId: 'museum'), throwsStateError);
    expect(() => valid.validateAction(ReplanAction.replace, before,
      replacementId: 'booking'), throwsStateError);
  });

  test('add and optimize cannot silently remove selected stops', () {
    final before = candidates.take(3).toList();
    expect(() => parse([1, 2, 4, 3]).validateAction(ReplanAction.add, before),
      returnsNormally);
    expect(() => parse([1, 4, 3]).validateAction(ReplanAction.add, before),
      throwsStateError);
    expect(() => parse([1, 3, 2]).validateAction(ReplanAction.optimize, before),
      returnsNormally);
    expect(() => parse([1, 4, 3]).validateAction(ReplanAction.optimize, before),
      throwsStateError);
    expect(parse([1, 2, 3]).hasChanges(before), isFalse);
    expect(parse([1, 3, 2]).hasChanges(before), isTrue);
  });

  test('relax removes flexible stops without adding new ones', () {
    final before = candidates.take(3).toList();
    expect(() => parse([1, 3]).validateAction(ReplanAction.relax, before),
      returnsNormally);
    expect(() => parse([1, 4, 3]).validateAction(ReplanAction.relax, before),
      throwsStateError);
  });

  test('adding beyond pace keeps four original activities and adds a fifth', () {
    final before = [
      ...candidates.take(3),
      ReplanCandidate.existing(ItineraryActivity(id: 'park', title: 'Park',
        time: '', description: '', date: day, placeId: 'park')),
    ];
    final plan = ReplanOrder.fromSelection(before: before,
      place: candidates.last.place!, action: ReplanAction.add);
    expect(plan.ordered.length, 5);
    expect(plan.removed, isEmpty);
    expect(plan.ordered.take(4).map((item) => item.activity!.id),
      ['booking', 'museum', 'visited', 'park']);
    expect(plan.ordered.last.place!.id, 'c');
  });

  test('selected replacement preserves exact slot and other stops', () {
    final plan = ReplanOrder.fromSelection(before: candidates.take(3).toList(),
      place: candidates.last.place!, action: ReplanAction.replace, replacementId: 'museum');
    expect(plan.ordered[1].place!.id, 'c');
    expect(plan.removed.single.activity!.id, 'museum');
    expect(() => ReplanOrder.fromSelection(before: candidates.take(3).toList(),
      place: candidates.last.place!, action: ReplanAction.replace, replacementId: 'booking'),
      throwsStateError);
  });

  test('protects fixed times and custom activities', () {
    expect(ReplanCandidate.isProtected(ItineraryActivity(id: 'fixed',
      title: 'Timed', time: '12:00', description: '', date: day, placeId: 'p')), isTrue);
    expect(ReplanCandidate.isProtected(ItineraryActivity(id: 'custom',
      title: 'Custom', time: '', description: '', date: day)), isTrue);
    expect(ReplanCandidate.isProtected(flexible), isFalse);
  });
}
