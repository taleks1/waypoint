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
  /// Index of the stay containing today, or null outside the trip.
  static int? currentCityIndex(TripCitySchedule? schedule, DateTime start,
      {DateTime? now}) {
    if (schedule == null) return null;
    final day = TripCitySchedule.dayNumber(start, TripEditPlan.day(now ?? DateTime.now()));
    final city = schedule.destinationForDay(day);
    return city == null ? null : schedule.destinations.indexOf(city);
  }

  /// The current stay must include today and every day already spent in it.
  /// Future stays can be shortened to one day; completed stays keep their duration.
  static int minimumStayDays(TripCitySchedule? schedule, DateTime start,
      int index, {DateTime? now}) {
    final current = currentCityIndex(schedule, start, now: now);
    if (schedule == null || current == null || index > current || index < 0) {
      return 1;
    }
    if (index < current) return schedule.days[index];
    return TripCitySchedule.dayNumber(start, TripEditPlan.day(now ?? DateTime.now())) -
        schedule.firstDay(current) + 1;
  }

  static bool canReplaceCity(TripCitySchedule? schedule, DateTime start,
      DateTime end, int index, {DateTime? now}) {
    final today = TripEditPlan.day(now ?? DateTime.now());
    if (TripEditPlan.day(start).isAfter(today)) return true;
    final current = currentCityIndex(schedule, start, now: today);
    return current != null && !TripEditPlan.day(end).isBefore(today) && index > current;
  }

  static void validateRouteEdit({
    required DateTime oldStart, required DateTime oldEnd,
    required TripCitySchedule? oldSchedule,
    required DateTime newStart, required DateTime newEnd,
    required TripCitySchedule newSchedule, DateTime? now,
  }) {
    final today = TripEditPlan.day(now ?? DateTime.now());
    if (TripEditPlan.day(oldStart).isAfter(today)) {
      if (!TripEditPlan.day(newStart).isAfter(today)) {
        throw StateError('Choose a future departure date for the revised city schedule.');
      }
      return;
    }
    final current = currentCityIndex(oldSchedule, oldStart, now: today);
    if (oldSchedule == null || current == null ||
        TripEditPlan.day(oldEnd).isBefore(today) ||
        !TripEditPlan.sameDay(oldStart, newStart) ||
        TripEditPlan.day(newEnd).isBefore(TripEditPlan.day(oldEnd)) ||
        newSchedule.destinations.length <= current) {
      throw StateError('Keep the original departure, do not shorten the trip dates, and preserve completed/current stays.');
    }
    final elapsed = minimumStayDays(oldSchedule, oldStart, current, now: today);
    for (var i = 0; i <= current; i++) {
      if (TripCitySchedule.key(oldSchedule.destinations[i]) !=
            TripCitySchedule.key(newSchedule.destinations[i]) ||
          (i < current && oldSchedule.days[i] != newSchedule.days[i]) ||
          (i == current && newSchedule.days[i] < elapsed)) {
        throw StateError('Keep completed stays and at least the elapsed days of your current city.');
      }
    }
  }

  /// New city stays and additional ordinal days of existing stays need
  /// plans; previously scheduled ordinal days are migrated, not duplicated.
  static List<int> addedDays({
    required TripCitySchedule? oldSchedule,
    required List<Destination> oldCities,
    required TripCitySchedule newSchedule,
    required int cityIndex,
    required DateTime newStart,
    required int oldTotalDays,
    DateTime? now,
  }) {
    final key = TripCitySchedule.key(newSchedule.destinations[cityIndex]);
    final oldIndex = oldSchedule?.destinations.indexWhere((city) =>
        TripCitySchedule.key(city) == key) ?? -1;
    final previousDays = oldIndex >= 0 ? oldSchedule!.days[oldIndex]
        : oldCities.any((city) => TripCitySchedule.key(city) == key)
          ? (oldCities.length == 1 ? oldTotalDays : newSchedule.days[cityIndex]) : 0;
    final first = newSchedule.firstDay(cityIndex);
    final last = newSchedule.lastDay(cityIndex);
    final today = TripCitySchedule.dayNumber(newStart, TripEditPlan.day(now ?? DateTime.now()));
    return [for (var day = first + previousDays; day <= last; day++)
      if (day >= today) day];
  }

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
    DateTime? preserveBefore,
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
    if (activity.archived || activity.visited || activity.reservationId != null ||
        (preserveBefore != null && TripEditPlan.day(activity.date).isBefore(preserveBefore))) {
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
