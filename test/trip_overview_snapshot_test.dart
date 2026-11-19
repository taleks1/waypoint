import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip_overview_snapshot.dart';
import 'package:waypoint/features/trips/models/trip.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';

void main() {
  final trip = Trip(
    id: 't1', userId: 'owner', destination: 'Rome',
    startDate: DateTime(2026, 12, 4), endDate: DateTime(2026, 12, 7),
    travelers: 2, interests: const [],
  );
  ItineraryActivity activity(String id, int date, {bool archived = false,
    String? reservation, int position = 0}) => ItineraryActivity(
      id: id, title: id, description: '', time: '', position: position,
      date: DateTime(2026, 12, date), archived: archived, reservationId: reservation,
    );

  test('civil-day countdown and in-progress status', () {
    expect(TripOverviewSnapshot.statusFor(trip, DateTime(2026, 12, 2, 23, 59)), 'Starts in 2 days');
    expect(TripOverviewSnapshot.statusFor(trip, DateTime(2026, 12, 3, 23, 59)), 'Starts tomorrow');
    expect(TripOverviewSnapshot.statusFor(trip, DateTime(2026, 12, 4)), 'Day 1 of 4');
    expect(TripOverviewSnapshot.statusFor(trip, DateTime(2026, 12, 6)), 'Day 3 of 4');
    expect(TripOverviewSnapshot.statusFor(trip, DateTime(2026, 12, 8)), 'Trip completed');
  });

  test('shows next planned day, skips archived entries and linked reservations', () {
    final booking = TripReservation(
      id: 'hotel', type: ReservationType.accommodation, title: 'Hotel',
      date: DateTime(2026, 12, 5),
    );
    final summary = TripOverviewSnapshot.build(trip: trip, now: DateTime(2026, 12, 4),
      activities: [
        activity('archived', 4, archived: true),
        activity('linked', 5, reservation: 'hotel'),
        activity('second', 6, position: 3),
        activity('first', 6, position: 1),
        activity('outOfRange', 8),
      ], reservations: [booking]);
    expect(summary.plannedStops, 2);
    expect(summary.featuredDay, DateTime(2026, 12, 6));
    expect(summary.featuredStops.map((e) => e.title), ['first', 'second']);
    expect(summary.nextReservation?.title, 'Hotel');
  });

  test('displays expense totals in original currencies, never combines currencies', () {
    final summary = TripOverviewSnapshot.build(trip: trip, now: DateTime(2026, 12, 4),
      activities: [], reservations: [], groupExpenses: [
        {'amount': 100, 'currency': 'EUR'},
        {'amount': 30, 'currency': 'EUR'},
        {'amount': 2000, 'currency': 'MKD'},
        {'amount': -10, 'currency': 'EUR'},
      ]);
    expect(summary.groupSpending, {'EUR': 130, 'MKD': 2000});
    expect(summary.featuredStops, isEmpty);
    expect(summary.reservationCount, 0);
    expect(summary.featuredDay, DateTime(2026, 12, 4));
  });

  test('completed trip presents its last day rather than inventing upcoming activities', () {
    final summary = TripOverviewSnapshot.build(trip: trip, now: DateTime(2027, 1, 1),
      activities: [activity('first', 4)], reservations: []);
    expect(summary.featuredDay, DateTime(2026, 12, 7));
    expect(summary.nextReservation, isNull);
  });
}
