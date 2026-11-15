import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';
import 'package:waypoint/features/trips/widgets/reservation_summary.dart';

void main() {
  testWidgets('flight summary shows airport codes and local times in a narrow card',
      (tester) async {
    final booking = TripReservation(
      id: 'flight', type: ReservationType.flight, title: 'Flight',
      date: DateTime(2026, 12, 4), departureAirport: 'SKP',
      arrivalAirport: 'FCO', startTime: '06:30', endTime: '08:15',
      provider: 'Airline', flightNumber: 'W6 1234',
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 200, child: ReservationSummary(booking: booking)),
    ))));
    expect(find.text('SKP'), findsOneWidget);
    expect(find.text('FCO'), findsOneWidget);
    expect(find.text('06:30'), findsOneWidget);
    expect(find.text('08:15'), findsOneWidget);
    expect(find.text('Airline · W6 1234'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stay summary uses calendar nights and supports missing checkout',
      (tester) async {
    final booking = TripReservation(
      id: 'stay', type: ReservationType.accommodation, title: 'Hotel',
      date: DateTime(2026, 12, 4), endDate: DateTime(2026, 12, 7),
      roomType: 'Double', guestDetails: '2 adults',
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 200, child: ReservationSummary(booking: booking)),
    ))));
    expect(find.text('3 nights'), findsOneWidget);
    expect(find.textContaining('Double'), findsNothing);
    expect(find.text('Check-in'), findsOneWidget);
    expect(find.text('Check-out'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final old = TripReservation(id: 'old', type: ReservationType.accommodation,
      title: 'Old hotel', date: DateTime(2026, 12, 4));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 200, child: ReservationSummary(booking: old)),
    ))));
    expect(find.text('Check-out'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
