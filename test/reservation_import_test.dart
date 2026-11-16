import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/reservation_import_service.dart';

void main() {
  test('booking extraction validates fields without guessing missing values', () {
    final result = ReservationImportResult.fromJson({
      'departureAirport': 'skp', 'arrivalAirport': 'FCO',
      'startDate': '2026-12-04', 'endDate': '2026-12-03',
      'startTime': '06:30', 'endTime': '25:00',
      'amount': 120, 'currency': 'EUR', 'flightNumber': 'W6 1234',
    });
    expect(result.departureAirport, 'SKP');
    expect(result.arrivalAirport, 'FCO');
    expect(result.startDate, DateTime(2026, 12, 4));
    expect(result.endDate, isNull);
    expect(result.startTime, '06:30');
    expect(result.endTime, isEmpty);
    expect(result.amount, 120);
    expect(result.currency, 'EUR');
    expect(result.title, isEmpty);
  });
  test('recognizes explicit return-ticket totals without calling them one-way fares', () {
    final total = ReservationImportResult.fromJson({
      'amount': 185.90, 'currency': 'EUR', 'costScope': 'booking_total',
      'flightNumber': 'W6 1234',
    });
    expect(total.amount, 185.90);
    expect(total.currency, 'EUR');
    expect(total.costScope, ImportedCostScope.bookingTotal);

    final leg = ReservationImportResult.fromJson({
      'amount': '39,99', 'currency': 'MKD', 'costScope': 'single_leg',
    });
    expect(leg.amount, 39.99);
    expect(leg.costScope, ImportedCostScope.singleLeg);
    final missing = ReservationImportResult.fromJson({
      'amount': null, 'currency': 'EUR', 'costScope': 'booking_total',
    });
    expect(missing.amount, isNull);
    expect(missing.costScope, ImportedCostScope.unspecified);
  });

  test('rejects invalid and oversized data', () {
    final result = ReservationImportResult.fromJson({
      'startDate': '2026-02-30', 'departureAirport': 'Rome',
      'amount': -5, 'currency': 'unknown', 'title': List.filled(161, 'x').join(),
    });
    expect(result.startDate, isNull);
    expect(result.departureAirport, isEmpty);
    expect(result.amount, isNull);
    expect(result.currency, isEmpty);
    expect(result.title, isEmpty);
  });
}
