import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';
import 'package:waypoint/features/trips/widgets/trip_overview_dashboard.dart';

void main() {
  final trip = Trip(
    id: 'trip', userId: 'owner', destination: 'Rome, Italy',
    startDate: DateTime(2026, 12, 4),
    endDate: DateTime(2026, 12, 7),
    travelers: 2, interests: const [],
  );
  ItineraryActivity stop(String id, int day) => ItineraryActivity(
    id: id, title: 'Colosseum', time: '09:30', description: '',
    date: DateTime(2026, 12, day),
  );
  final booking = TripReservation(id: 'stay', type: ReservationType.accommodation,
    title: 'Hotel Roma', date: DateTime(2026, 12, 5));

  testWidgets('dashboard shows real counts and expense currencies separately', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var reservationOpens = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: TripOverviewDashboard(
        trip: trip, now: DateTime(2026, 12, 2), activities: [stop('a', 4)],
        bookings: [booking], canSeeGroupExpenses: true,
        groupExpenses: const [
          {'amount': 150.0, 'currency': 'EUR'},
          {'amount': 2000.0, 'currency': 'MKD'},
        ],
        onOpenDay: (_) {},
        onItinerary: () {}, onExplore: () {}, onMap: () {},
        onBudget: () {}, onReservations: () => reservationOpens++, onTripmates: () {},
      ),
    ))));
    await tester.pump();
    expect(find.text('Your itinerary'), findsNothing);
    expect(find.text('Itinerary'), findsNothing);
    expect(find.text('Colosseum'), findsNothing);
    expect(find.textContaining('EUR 150.00'), findsOneWidget);
    expect(find.textContaining('MKD 2000.00'), findsOneWidget);
    expect(find.byKey(const ValueKey('trip-status-badge')), findsOneWidget);
    expect(find.text('Starts in 2 days'), findsOneWidget);
    final statusBadge = tester.widget<Container>(
      find.byKey(const ValueKey('trip-status-badge')));
    expect((statusBadge.decoration! as BoxDecoration).borderRadius,
      BorderRadius.circular(999));
    final badgeRect = tester.getRect(find.byKey(
      const ValueKey('trip-status-badge')));
    final cardRect = tester.getRect(find.byKey(
      const ValueKey('trip-at-a-glance-card')));
    expect(badgeRect.top, lessThan(cardRect.top));
    expect(badgeRect.right, lessThan(cardRect.right));
    expect(find.byKey(const ValueKey('overview-reservations-warning')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('View all'));
    await tester.tap(find.text('View all'));
    expect(reservationOpens, 1);
  });

  testWidgets('overview warns when a hotel is outside edited trip dates', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = 0;
    final oldHotel = TripReservation(
      id: 'old-hotel',
      type: ReservationType.accommodation,
      title: 'Old Rome hotel',
      date: DateTime(2026, 11, 30),
      endDate: DateTime(2026, 12, 3),
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: TripOverviewDashboard(
        trip: trip,
        now: DateTime(2026, 12, 2),
        activities: const [],
        bookings: [oldHotel],
        onOpenDay: (_) {},
        onItinerary: () {},
        onExplore: () {},
        onMap: () {},
        onBudget: () {},
        onReservations: () => opened++,
        onTripmates: () {},
      )),
    )));
    expect(find.byKey(const ValueKey('overview-reservations-warning')), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(find.text('1 reservation needs review'), findsOneWidget);
    expect(tester.widget<Text>(find.text('1 reservation needs review')).maxLines, 1);
    expect(find.textContaining('Booking dates do not match the trip'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('overview-reservations-warning')));
    await tester.tap(find.byKey(const ValueKey('overview-reservations-warning')));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard shows safe loading and expense restrictions', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: TripOverviewDashboard(
        trip: trip, now: DateTime(2026, 12, 2), canSeeGroupExpenses: false,
        onOpenDay: (_) {}, onItinerary: () {}, onExplore: () {},
        onMap: () {}, onBudget: () {}, onReservations: () {},
        onTripmates: () {},
      ),
    ))));
    expect(find.text('Your itinerary'), findsNothing);
    expect(find.text('…'), findsNWidgets(2));
    expect(find.text('Loading reservations…'), findsOneWidget);
    expect(find.text('Shared expenses are restricted'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
