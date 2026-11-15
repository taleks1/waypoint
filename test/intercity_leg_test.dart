import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/intercity_leg.dart';
import 'package:waypoint/features/trips/models/trip_city_schedule.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';
import 'package:waypoint/features/trips/services/destination_search_service.dart';

void main() {
  const rome = Destination(city: 'Rome', country: 'Italy', countryCode: 'IT',
    latitude: 41.9, longitude: 12.5);
  const florence = Destination(city: 'Florence', country: 'Italy', countryCode: 'IT',
    latitude: 43.77, longitude: 11.25);
  const venice = Destination(city: 'Venice', country: 'Italy', countryCode: 'IT',
    latitude: 45.44, longitude: 12.33);
  final start = DateTime(2027, 6, 10);
  final schedule = TripCitySchedule.create([rome, florence, venice], [4, 2, 3], 9);

  test('one transfer per transition, with correct arrival and prior day', () {
    final legs = IntercityLeg.forSchedule(schedule, start);
    expect(legs.map((leg) => leg.label), ['Rome → Florence', 'Florence → Venice']);
    expect(legs.map((leg) => leg.arrivalDay), [5, 7]);
    expect(legs.first.departureDate, DateTime(2027, 6, 13));
    expect(legs.first.arrivalDate, DateTime(2027, 6, 14));
    expect(IntercityLeg.forSchedule(null, start), isEmpty);
    expect(IntercityLeg.forSchedule(TripCitySchedule.create([rome], [9], 9), start), isEmpty);
  });
  test('draft is prefilled, linked to itinerary and transport category', () {
    final leg = IntercityLeg.forSchedule(schedule, start).first;
    final draft = leg.draft(ReservationType.trainBus, 'Train');
    expect(draft.id, isEmpty);
    expect(draft.from, rome.displayName);
    expect(draft.to, florence.displayName);
    expect(draft.date, leg.arrivalDate);
    expect(draft.addToItinerary, isTrue);
    expect(TripReservation.fromMap('saved', draft.toMap()).intercity, isTrue);
    expect(draft.type.expenseCategory, 'Transport');
    expect(draft.validate(), isNull);
    expect(leg.matches(draft), isTrue);
    expect(leg.directions(driving: false).queryParameters['travelmode'], 'transit');
  });
  test('taxi and other transport drafts link to the city transition', () {
    final leg = IntercityLeg.forSchedule(schedule, start).first;
    for (final type in [ReservationType.taxi, ReservationType.otherTransport]) {
      final draft = leg.draft(type, type.label);
      expect(draft.isTransport, isTrue);
      expect(draft.type.expenseCategory, 'Transport');
      expect(draft.addToItinerary, isTrue);
      expect(draft.intercity, isTrue);
      expect(draft.validate(), isNull);
      expect(leg.matches(draft), isTrue);
      expect(TripReservation.fromMap('saved', draft.toMap()).type, type);
    }
  });
  test('only correct endpoints and transition dates match existing bookings', () {
    final leg = IntercityLeg.forSchedule(schedule, start).first;
    TripReservation booking(String from, String to, DateTime date,
      {ReservationType type = ReservationType.trainBus}) =>
        TripReservation(id: 'booking', type: type, title: 'Booking', date: date,
          from: from, to: to);
    expect(leg.matches(booking('Rome', 'Florence', leg.departureDate)), isTrue);
    expect(leg.matches(booking('Rome, Italy', 'Florence, Italy', leg.arrivalDate)), isTrue);
    expect(leg.matches(booking('Florence', 'Rome', leg.arrivalDate)), isFalse);
    expect(leg.matches(booking('Rome', 'Venice', leg.arrivalDate)), isFalse);
    expect(leg.matches(booking('Rome', 'Florence', start)), isFalse);
    expect(leg.matches(booking('Rome', 'Florence', leg.arrivalDate,
      type: ReservationType.accommodation)), isFalse);
  });
  test('overnight arrival must match scheduled city day, car rental may span stays', () {
    final leg = IntercityLeg.forSchedule(schedule, start).first;
    TripReservation booking(ReservationType type, DateTime end) => TripReservation(
      id: 'b', type: type, title: 'Transfer', date: leg.departureDate,
      endDate: end, from: rome.displayName, to: florence.displayName);
    expect(leg.matches(booking(ReservationType.trainBus, leg.arrivalDate)), isTrue);
    expect(leg.matches(booking(ReservationType.trainBus, leg.departureDate)), isFalse);
    expect(leg.matches(booking(ReservationType.carRental, DateTime(2027, 6, 18))), isTrue);
    final unrelated = TripReservation(id: 'hotel', type: ReservationType.accommodation,
      title: 'Hotel', date: leg.arrivalDate);
    expect(IntercityLeg.needingReview([], [unrelated]), isEmpty);
    final older = booking(ReservationType.trainBus, leg.arrivalDate);
    expect(IntercityLeg.needingReview([], [older], previous: [leg]), [older]);
  });
  test('changing schedule recomputes transfer date without modifying booking', () {
    final leg = IntercityLeg.forSchedule(schedule, start).first;
    final booking = leg.draft(ReservationType.trainBus, 'Train');
    final revised = TripCitySchedule.create([rome, florence, venice], [2, 4, 3], 9);
    final next = IntercityLeg.forSchedule(revised, start).first;
    expect(next.arrivalDay, 3);
    expect(next.matches(booking), isFalse);
    expect(booking.date, DateTime(2027, 6, 14));
    expect(IntercityLeg.needingReview([next], [booking]), [booking]);
    expect(IntercityLeg.needingReview([leg], [booking]), isEmpty);
  });
}
