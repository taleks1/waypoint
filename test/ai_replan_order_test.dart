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
  test('protects fixed times and custom activities', () {
    expect(ReplanCandidate.isProtected(ItineraryActivity(id: 'fixed',
      title: 'Timed', time: '12:00', description: '', date: day, placeId: 'p')), isTrue);
    expect(ReplanCandidate.isProtected(ItineraryActivity(id: 'custom',
      title: 'Custom', time: '', description: '', date: day)), isTrue);
    expect(ReplanCandidate.isProtected(flexible), isFalse);
  });
}
