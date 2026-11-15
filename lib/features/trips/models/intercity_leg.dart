import '../services/destination_search_service.dart';
import 'trip_city_schedule.dart';
import 'trip_reservation.dart';

/// A transfer is derived from the saved city schedule, never a fake booking.
class IntercityLeg {
  const IntercityLeg({required this.from, required this.to,
    required this.departureDate, required this.arrivalDate, required this.arrivalDay,
    required this.allowShortFrom, required this.allowShortTo});

  final Destination from, to;
  final DateTime departureDate, arrivalDate;
  final int arrivalDay;
  final bool allowShortFrom, allowShortTo;

  String get label => '${from.city} → ${to.city}';
  String get key => '${TripCitySchedule.key(from)}|${TripCitySchedule.key(to)}|$arrivalDay';

  static List<IntercityLeg> forSchedule(TripCitySchedule? schedule, DateTime start) {
    if (schedule == null) return [];
    bool uniqueName(Destination city) => schedule.destinations
        .where((item) => _normalize(item.city) == _normalize(city.city)).length == 1;
    return [
      for (var i = 1; i < schedule.destinations.length; i++)
        IntercityLeg(from: schedule.destinations[i - 1], to: schedule.destinations[i],
          departureDate: TripCitySchedule.dateFor(start, schedule.lastDay(i - 1)),
          arrivalDate: TripCitySchedule.dateFor(start, schedule.firstDay(i)),
          arrivalDay: schedule.firstDay(i),
          allowShortFrom: uniqueName(schedule.destinations[i - 1]),
          allowShortTo: uniqueName(schedule.destinations[i])),
    ];
  }

  static String _normalize(String value) => value.trim().toLowerCase()
      .replaceAll(RegExp(r'\s*,\s*'), ', ').replaceAll(RegExp(r'\s+'), ' ');

  bool _matchesCity(String value, Destination city, bool allowShort) {
    final name = _normalize(value);
    return name == _normalize(city.displayName) ||
        (allowShort && name == _normalize(city.city));
  }

  /// Existing bookings are suggested only when both endpoints and the
  /// transition dates match. Unrelated city bookings are never moved.
  bool matches(TripReservation booking) {
    if (![ReservationType.flight, ReservationType.trainBus, ReservationType.carRental]
        .contains(booking.type)) {
      return false;
    }
    if (!_matchesCity(booking.from, from, allowShortFrom) ||
        !_matchesCity(booking.to, to, allowShortTo)) {
      return false;
    }
    final day = TripReservation.dayKey(booking.date);
    final first = TripReservation.dayKey(departureDate);
    final last = TripReservation.dayKey(arrivalDate);
    return day == first || day == last;
  }

  TripReservation draft(ReservationType type, String mode) => TripReservation(
    id: '', type: type, title: '$mode · $label', date: arrivalDate,
    endDate: arrivalDate, from: from.displayName, to: to.displayName,
    addToItinerary: true,
  );

  Uri directions({required bool driving}) => Uri.https('www.google.com', '/maps/dir/', {
    'api': '1', 'origin': from.displayName, 'destination': to.displayName,
    'travelmode': driving ? 'driving' : 'transit',
  });
}
