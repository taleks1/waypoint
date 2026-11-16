import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';
import 'package:waypoint/features/trips/models/trip.dart';
import 'package:waypoint/features/trips/models/trip_city_overview.dart';
import 'package:waypoint/features/trips/models/trip_city_schedule.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';
import 'package:waypoint/features/trips/services/destination_search_service.dart';
import 'package:waypoint/features/trips/widgets/trip_city_overview.dart';

void main() {
  const cities = [
    Destination(city: 'Rome', country: 'Italy', countryCode: 'IT', latitude: 41.9, longitude: 12.5),
    Destination(city: 'Florence', country: 'Italy', countryCode: 'IT', latitude: 43.77, longitude: 11.25),
  ];
  final start = DateTime(2026, 12, 4);
  final schedule = TripCitySchedule.create(cities, [2, 2], 4);
  final trip = Trip(id: 'trip', userId: 'owner', destination: 'Rome, Italy',
    destinations: cities, citySchedule: schedule, startDate: start,
    endDate: DateTime(2026, 12, 7), travelers: 1, interests: []);
  ItineraryActivity stop(String id, int day, {bool archived = false, String? reservation}) =>
      ItineraryActivity(id: id, title: id, time: '', description: '',
        date: DateTime(2026, 12, day), archived: archived, reservationId: reservation);
  final hotel = TripReservation(id: 'hotel', type: ReservationType.accommodation,
    title: 'Hotel Florence', date: DateTime(2026, 12, 6));

  test('city counts exclude archived and linked reservations; check-ins use start date', () {
    final stays = CityStayOverview.forSchedule(schedule, start, activities: [
      stop('a', 4), stop('b', 5), stop('c', 6),
      stop('archived', 6, archived: true), stop('hotel', 6, reservation: 'hotel'),
      stop('outside', 8),
    ], bookings: [hotel]);
    expect(stays.map((s) => s.placeCount), [2, 1]);
    expect(stays.first.checkIns, isEmpty);
    expect(stays.last.checkIns!.single.title, 'Hotel Florence');
    expect(stays.last.firstDate, DateTime(2026, 12, 6));
    expect(CityStayOverview.forSchedule(schedule, start).first.placeCount, isNull);
  });

  testWidgets('city and transfer cards open their first scheduled day', (tester) async {
    DateTime? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: TripCityOverview(trip: trip, activities: [], bookings: [hotel],
        onDaySelected: (date) => selected = date),
    ))));
    expect(find.text('Check-in: Hotel Florence'), findsOneWidget);
    expect(find.text('Days 1–2'), findsOneWidget);
    expect(find.text('Days 3–4'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('city-overview-1')));
    expect(selected, DateTime(2026, 12, 6));
    await tester.tap(find.byKey(const ValueKey('city-overview-0')));
    expect(selected, start);
    await tester.tap(find.byKey(const ValueKey('city-transfer-3')));
    expect(selected, DateTime(2026, 12, 6));
  });
}
