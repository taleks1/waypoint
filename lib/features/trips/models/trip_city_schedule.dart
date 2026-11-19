import 'package:latlong2/latlong.dart';

import '../services/destination_search_service.dart';

/// Ordered, contiguous city stays. All dates are calendar dates, inclusive.
class TripCitySchedule {
  const TripCitySchedule._(this.destinations, this.days);
  final List<Destination> destinations;
  final List<int> days;

  static const maxCities = 5;

  static String key(Destination city) =>
      '${city.city.trim().toLowerCase()}|${city.countryCode.toUpperCase()}|${city.latitude}|${city.longitude}';

  static bool valid(List<int> days, int cityCount, int totalDays) =>
      cityCount > 0 && cityCount <= maxCities && days.length == cityCount &&
      days.every((count) => count > 0) && days.fold<int>(0, (a, b) => a + b) == totalDays;

  static List<int> balanced(int cityCount, int totalDays) {
    if (cityCount < 1 || cityCount > maxCities || totalDays < cityCount) {
      throw StateError('Choose at least one day for every destination.');
    }
    return List.generate(cityCount, (i) => totalDays ~/ cityCount +
      (i < totalDays % cityCount ? 1 : 0));
  }

  factory TripCitySchedule.create(List<Destination> cities, List<int> days, int totalDays) {
    if (!valid(days, cities.length, totalDays) ||
        cities.map(key).toSet().length != cities.length) {
      throw StateError('Allocate every trip day exactly once, with at least one day per city.');
    }
    return TripCitySchedule._(List.unmodifiable(cities), List.unmodifiable(days));
  }

  /// Reject stale or mismatched allocation after trip edits, rather than
  /// applying a city schedule to the wrong dates or destinations.
  static TripCitySchedule? fromMap(Object? raw, List<Destination> cities, int totalDays) {
    if (raw is! List || raw.length != cities.length || cities.isEmpty) return null;
    final counts = <int>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map || item['cityKey'] != key(cities[i]) || item['days'] is! int) {
        return null;
      }
      counts.add(item['days'] as int);
    }
    if (!valid(counts, cities.length, totalDays) || cities.map(key).toSet().length != cities.length) {
      return null;
    }
    return TripCitySchedule.create(cities, counts, totalDays);
  }

  List<Map<String, dynamic>> toMap() => [
    for (var i = 0; i < destinations.length; i++)
      {'cityKey': key(destinations[i]), 'days': days[i]},
  ];

  /// Match an explicitly selected Explore city, or infer the nearest
  /// scheduled city for a place added from global Explore or Saved.
  int? cityIndexForPlace(double latitude, double longitude, {String? cityKey}) {
    if (!latitude.isFinite || !longitude.isFinite ||
        latitude.abs() > 90 || longitude.abs() > 180) {
      return null;
    }
    final point = LatLng(latitude, longitude);
    int? nearest;
    var best = double.infinity;
    for (var i = 0; i < destinations.length; i++) {
      final city = destinations[i];
      if (cityKey != null && key(city) != cityKey) continue;
      final distance = const Distance().as(LengthUnit.Meter,
          LatLng(city.latitude, city.longitude), point);
      if (distance <= 12000 && distance < best) {
        best = distance;
        nearest = i;
      }
    }
    return nearest;
  }

  bool allowsPlaceOnDay(int day, double latitude, double longitude, {String? cityKey}) {
    final index = cityIndexForPlace(latitude, longitude, cityKey: cityKey);
    return index != null && day >= firstDay(index) && day <= lastDay(index);
  }

  int firstDay(int index) => days.take(index).fold<int>(1, (a, b) => a + b);
  int lastDay(int index) => firstDay(index) + days[index] - 1;

  int? cityIndexForDay(int day) {
    if (day < 1) return null;
    for (var i = 0; i < days.length; i++) {
      if (day <= lastDay(i)) return i;
    }
    return null;
  }

  Destination? destinationForDay(int day) {
    final index = cityIndexForDay(day);
    return index == null ? null : destinations[index];
  }

  List<DateTime> datesForCity(DateTime start, int index) =>
      List.generate(days[index], (offset) => dateFor(start, firstDay(index) + offset));

  static int dayNumber(DateTime start, DateTime date) =>
      DateTime.utc(date.year, date.month, date.day)
          .difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1;

  static DateTime dateFor(DateTime start, int day) =>
      DateTime(start.year, start.month, start.day + day - 1);
}
