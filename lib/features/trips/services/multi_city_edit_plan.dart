import '../models/itinerary_activity.dart';
import '../models/trip_city_schedule.dart';
import 'destination_search_service.dart';
import 'trip_edit_plan.dart';

class CityActivityChange {
  const CityActivityChange(this.activity, this.edit, this.city);
  final ItineraryActivity activity;
  final TripActivityEdit edit;
  final Destination? city;
}

class MultiCityEditPlan {
  /// Preserve each flexible visit's day within its original city stay.
  /// Never shift reservations or visited activities. A fixed-time stop that
  /// no longer fits is archived rather than silently rescheduled.
  static CityActivityChange activity({
    required ItineraryActivity activity,
    required DateTime oldStart,
    required TripCitySchedule? oldSchedule,
    required List<Destination> oldCities,
    required DateTime newStart,
    required TripCitySchedule newSchedule,
  }) {
    final oldDay = TripCitySchedule.dayNumber(oldStart, activity.date);
    var city = oldSchedule?.destinationForDay(oldDay);
    if (oldSchedule == null && oldCities.length == 1) {
      city = oldCities.first;
    } else if (oldSchedule == null && oldCities.isNotEmpty &&
        activity.latitude != null && activity.longitude != null) {
      // Legacy trips have no trustworthy city/day mapping. Infer only from
      // real coordinates close to a known city.
      final lookup = TripCitySchedule.create(oldCities,
        List.filled(oldCities.length, 1), oldCities.length);
      final index = lookup.cityIndexForPlace(activity.latitude!, activity.longitude!);
      if (index != null) city = oldCities[index];
    }
    CityActivityChange result(TripActivityEdit edit) =>
        CityActivityChange(activity, edit, city);
    if (activity.archived || activity.visited || activity.reservationId != null) {
      return result(const TripActivityEdit(TripActivityEditKind.keep));
    }
    if (city == null) {
      return result(const TripActivityEdit(TripActivityEditKind.archive, reason: 'cityUnassigned'));
    }
    final cityKey = TripCitySchedule.key(city);
    final nextIndex = newSchedule.destinations.indexWhere((item) =>
        TripCitySchedule.key(item) == cityKey);
    if (nextIndex < 0) {
      return result(const TripActivityEdit(TripActivityEditKind.archive, reason: 'cityRemoved'));
    }
    final newDay = TripCitySchedule.dayNumber(newStart, activity.date);
    final first = newSchedule.firstDay(nextIndex);
    final last = newSchedule.lastDay(nextIndex);
    if (activity.time.isNotEmpty) {
      return result(newDay >= first && newDay <= last
          ? const TripActivityEdit(TripActivityEditKind.keep)
          : const TripActivityEdit(TripActivityEditKind.archive, reason: 'fixedTimeOutsideCity'));
    }
    int offset;
    if (oldSchedule != null) {
      final oldIndex = oldSchedule.destinations.indexWhere((item) =>
          TripCitySchedule.key(item) == cityKey);
      offset = oldDay - oldSchedule.firstDay(oldIndex);
    } else if (oldCities.length == 1) {
      offset = oldDay - 1;
    } else {
      // Legacy places already on an appropriate day remain there; otherwise
      // assign to the first day of their identified city.
      offset = newDay >= first && newDay <= last ? newDay - first : 0;
    }
    if (offset < 0 || first + offset > last) {
      return result(const TripActivityEdit(TripActivityEditKind.archive, reason: 'cityStayShortened'));
    }
    final target = TripCitySchedule.dateFor(newStart, first + offset);
    return result(TripEditPlan.sameDay(target, activity.date)
        ? const TripActivityEdit(TripActivityEditKind.keep)
        : TripActivityEdit(TripActivityEditKind.move, date: target));
  }
}
