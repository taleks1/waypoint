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

  int firstDay(int index) => days.take(index).fold<int>(1, (a, b) => a + b);
  int lastDay(int index) => firstDay(index) + days[index] - 1;

  Destination? destinationForDay(int day) {
    if (day < 1) return null;
    for (var i = 0; i < days.length; i++) {
      if (day <= lastDay(i)) return destinations[i];
    }
    return null;
  }

  static int dayNumber(DateTime start, DateTime date) =>
      DateTime.utc(date.year, date.month, date.day)
          .difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1;

  static DateTime dateFor(DateTime start, int day) =>
      DateTime(start.year, start.month, start.day + day - 1);
}
