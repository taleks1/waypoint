import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/models/trip_reservation.dart';
import 'package:waypoint/features/trips/models/itinerary_activity.dart';

void main() {
  test('reservation round trip preserves local booking dates and times', () {
    final original = TripReservation(
      id: 'flight1', type: ReservationType.flight, title: 'Flight to Rome',
      date: DateTime(2026, 12, 4), endDate: DateTime(2026, 12, 5),
      startTime: '23:55', endTime: '01:20', provider: 'Airline',
      reference: 'ABC123', from: 'SKP', to: 'FCO',
      url: 'https://example.test/bookings', addToItinerary: true,
    );
    expect(original.validate(), isNull);
    final map = original.toMap();
    expect(map['date'], '2026-12-04');
    expect(map['endDate'], '2026-12-05');
    final decoded = TripReservation.fromMap(original.id, map);
    expect(decoded.toMap(), map);
    expect(decoded.type.expenseCategory, 'Transport');
    expect(decoded.addToItinerary, isTrue);
  });

  test('rejects invalid booking fields and unsafe links', () {
    expect(TripReservation.validTime('24:00'), isFalse);
    expect(TripReservation.validTime('09:60'), isFalse);
    expect(TripReservation.validTime(''), isTrue);
    expect(TripReservation.validUrl('javascript:alert(1)'), isFalse);
    expect(TripReservation.validUrl('https://user:pass@example.test'), isFalse);
    expect(TripReservation.validUrl('https://example.test/booking'), isTrue);
    expect(() => TripReservation.parseDay('2026-02-30'), throwsFormatException);
    final booking = TripReservation(id: '', type: ReservationType.accommodation,
      title: 'Hotel', date: DateTime(2026, 12, 5), endDate: DateTime(2026, 12, 4));
    expect(booking.validate(), isNotNull);
  });

  test('linked itinerary keeps booking identity and fixed local time', () {
    final activity = ItineraryActivity(
      id: 'reservation_flight1', title: 'Flight', time: '09:30',
      description: '', date: DateTime(2026, 12, 4), reservationId: 'flight1',
    );
    final result = ItineraryActivity.fromMap(activity.id, activity.toMap());
    expect(result.reservationId, 'flight1');
    expect(result.time, '09:30');
  });

  test('booking types map to existing budget categories', () {
    expect(ReservationType.accommodation.expenseCategory, 'Stay');
    expect(ReservationType.restaurant.expenseCategory, 'Food');
    expect(ReservationType.activity.expenseCategory, 'Activities');
    expect(ReservationType.trainBus.expenseCategory, 'Transport');
    expect(ReservationType.carRental.expenseCategory, 'Transport');
    expect(ReservationType.taxi.expenseCategory, 'Transport');
    expect(ReservationType.otherTransport.expenseCategory, 'Transport');
    expect(ReservationType.other.isTransport, isFalse);
    expect(ReservationType.other.expenseCategory, 'Other');
  });
}
