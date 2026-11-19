import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/trip_edit_plan.dart';

void main() {
  final start = DateTime(2027, 3, 26), end = DateTime(2027, 3, 30);
  TripActivityEdit edit(DateTime date, {
    DateTime? newStart, DateTime? newEnd, bool destinationChanged = false,
    bool visited = false, bool reservation = false, bool archived = false,
  }) => TripEditPlan.activity(
    date: date, oldStart: start, oldEnd: end,
    newStart: newStart ?? DateTime(2027, 4, 10),
    newEnd: newEnd ?? DateTime(2027, 4, 14),
    destinationChanged: destinationChanged, visited: visited,
    linkedReservation: reservation, archived: archived,
  );

  test('move Day 3 to Day 3 of new dates using calendar days', () {
    final result = edit(DateTime(2027, 3, 28));
    expect(result.kind, TripActivityEditKind.move);
    expect(result.date, DateTime(2027, 4, 12));
  });

  test('shorter trip archives overflow rather than deleting or clamping it', () {
    final result = edit(DateTime(2027, 3, 30), newEnd: DateTime(2027, 4, 12));
    expect(result.kind, TripActivityEditKind.archive);
    expect(result.reason, 'outsideTripDates');
  });

  test('new city archives the old plan but leaves actual reservations alone', () {
    expect(edit(start, destinationChanged: true).reason, 'destinationChanged');
    expect(edit(start, destinationChanged: true, reservation: true).kind, TripActivityEditKind.keep);
    expect(edit(start, destinationChanged: true, archived: true).kind, TripActivityEditKind.keep);
  });

  test('already visited activities keep their original dates if still in range', () {
    expect(edit(start, newStart: DateTime(2027, 3, 25), newEnd: end, visited: true).kind,
      TripActivityEditKind.keep);
    expect(edit(start, visited: true).kind, TripActivityEditKind.archive);
  });
  test('upcoming trips allow destination edits until departure day', () {
    final departure = DateTime(2027, 5, 10);
    expect(TripEditPlan.canChangeDestination(departure,
        now: DateTime(2027, 5, 9, 23, 59)), isTrue);
    expect(TripEditPlan.canChangeDestination(departure,
        now: DateTime(2027, 5, 10)), isFalse);
    expect(TripEditPlan.canChangeDestination(departure,
        now: DateTime(2027, 5, 12)), isFalse);
    expect(TripEditPlan.canChangeDestination(departure,
        now: DateTime(2027, 6, 1)), isFalse);
  });

  test('future trip cannot move its departure into the past', () {
    String? issue(DateTime departure) => TripEditPlan.dateEditError(
      oldStart: DateTime(2027, 5, 10),
      oldEnd: DateTime(2027, 5, 15),
      newStart: departure, newEnd: DateTime(2027, 5, 15),
      now: DateTime(2027, 5, 8));
    expect(issue(DateTime(2027, 5, 9)), isNull);
    expect(issue(DateTime(2027, 5, 8)), 'Choose a future departure date.');
    expect(issue(DateTime(2027, 5, 7)), 'Choose a future departure date.');
  });

  test('ongoing trip cannot change departure or shorten its return', () {
    String? issue(DateTime departure, DateTime returning) =>
      TripEditPlan.dateEditError(
        oldStart: DateTime(2027, 5, 10), oldEnd: DateTime(2027, 5, 15),
        newStart: departure, newEnd: returning,
        now: DateTime(2027, 5, 12));
    expect(issue(DateTime(2027, 5, 11), DateTime(2027, 5, 15)),
      'Departure is locked once the trip starts.');
    expect(issue(DateTime(2027, 5, 10), DateTime(2027, 5, 14)),
      'An ongoing trip can only extend its return date.');
    expect(issue(DateTime(2027, 5, 10), DateTime(2027, 5, 17)), isNull);
  });

  test('past trip dates are locked but unchanged dates are accepted', () {
    String? issue(DateTime departure, DateTime returning) =>
      TripEditPlan.dateEditError(
        oldStart: DateTime(2027, 5, 10), oldEnd: DateTime(2027, 5, 15),
        newStart: departure, newEnd: returning,
        now: DateTime(2027, 5, 17));
    expect(issue(DateTime(2027, 5, 10), DateTime(2027, 5, 15)), isNull);
    expect(issue(DateTime(2027, 5, 11), DateTime(2027, 5, 16)),
      'Past trips cannot be rescheduled.');
  });

  test('time of departure does not unlock the first calendar day', () {
    expect(TripEditPlan.canChangeDestination(DateTime(2027, 5, 10, 18),
        now: DateTime(2027, 5, 10, 8)), isFalse);
  });
  test('extension plans only additional ordinal days across DST', () {
    expect(TripEditPlan.addedDays(
      oldStart: DateTime(2027, 3, 26), oldEnd: DateTime(2027, 3, 28),
      newStart: DateTime(2027, 3, 26), newEnd: DateTime(2027, 3, 30),
      now: DateTime(2027, 3, 25),
    ), [DateTime(2027, 3, 29), DateTime(2027, 3, 30)]);
  });

  test('rescheduling without extension adds no days', () {
    expect(TripEditPlan.addedDays(
      oldStart: DateTime(2027, 3, 26), oldEnd: DateTime(2027, 3, 28),
      newStart: DateTime(2027, 4, 1), newEnd: DateTime(2027, 4, 3),
      now: DateTime(2027, 3, 25),
    ), isEmpty);
  });

  test('rescheduling and extending plans only extra day number', () {
    expect(TripEditPlan.addedDays(
      oldStart: DateTime(2027, 3, 26), oldEnd: DateTime(2027, 3, 28),
      newStart: DateTime(2027, 4, 1), newEnd: DateTime(2027, 4, 4),
      now: DateTime(2027, 3, 25),
    ), [DateTime(2027, 4, 4)]);
  });
}
