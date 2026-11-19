import 'itinerary_activity.dart';
import 'trip_city_schedule.dart';
import 'trip_reservation.dart';

/// Derive counts from the existing schedule. No places or bookings are moved.
class CityStayOverview {
  const CityStayOverview({
    required this.index, required this.firstDate, required this.lastDate,
    required this.dayCount, required this.placeCount, required this.checkIns,
  });

  final int index, dayCount;
  final DateTime firstDate, lastDate;
  final int? placeCount;
  final List<TripReservation>? checkIns;

  static List<CityStayOverview> forSchedule(TripCitySchedule schedule, DateTime start,
      {List<ItineraryActivity>? activities, List<TripReservation>? bookings}) {
    return List.generate(schedule.destinations.length, (index) {
      final first = schedule.firstDay(index);
      final last = schedule.lastDay(index);
      bool inStay(DateTime date) {
        final day = TripCitySchedule.dayNumber(start, date);
        return day >= first && day <= last;
      }
      return CityStayOverview(
        index: index,
        firstDate: TripCitySchedule.dateFor(start, first),
        lastDate: TripCitySchedule.dateFor(start, last),
        dayCount: schedule.days[index],
        placeCount: activities?.where((activity) =>
          !activity.archived && activity.reservationId == null && inStay(activity.date)).length,
        // Check-in dates indicate scheduled stays, not a verified hotel location.
        checkIns: bookings?.where((booking) =>
          booking.type == ReservationType.accommodation && inStay(booking.date)).toList(),
      );
    });
  }
}
