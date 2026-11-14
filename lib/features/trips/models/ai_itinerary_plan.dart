import '../../explore/models/explore_place.dart';
import 'ai_trip_preferences.dart';
import 'itinerary_activity.dart';
import 'trip_pace.dart';

/// Gemini decides the days and order. This class only validates its response
/// and resolves the numbered references to the original, verified places.
class AiItineraryPlan {
  static List<ItineraryActivity> parse({
    required Object? response,
    required List<ExplorePlace> candidates,
    required Set<String> requiredPlaceIds,
    required DateTime startDate,
    required DateTime endDate,
    required TripPace pace,
  }) {
    final days = AiTripPreferences.daysBetween(startDate, endDate);
    final limit = pace.placeLimit(days);
    if (response is! Map || response['stops'] is! List) {
      throw StateError('AI returned an invalid itinerary. Please try again.');
    }
    final stops = response['stops'] as List;
    if (stops.isEmpty || stops.length > limit) {
      throw StateError('AI returned an invalid number of stops. Please try again.');
    }
    final result = <ItineraryActivity>[];
    final used = <String>{};
    final dayCounts = <int, int>{};
    var previousDay = 0;
    for (final stop in stops) {
      if (stop is! Map || stop['day'] is! int || stop['place'] is! int) {
        throw StateError('AI returned an invalid stop. Please try again.');
      }
      final day = stop['day'] as int;
      final index = stop['place'] as int;
      if (day < 1 || day > days || day < previousDay ||
          index < 1 || index > candidates.length) {
        throw StateError('AI returned a stop outside your trip or place list. Please try again.');
      }
      final place = candidates[index - 1];
      if (!used.add(place.id)) {
        throw StateError('AI repeated a place. Please try again.');
      }
      final position = dayCounts[day] ?? 0;
      if (position >= pace.placesPerDay) {
        throw StateError('AI exceeded your daily travel pace. Please try again.');
      }
      dayCounts[day] = position + 1;
      previousDay = day;
      result.add(ItineraryActivity(
        id: '',
        title: place.name,
        time: '',
        position: position,
        description: '',
        date: DateTime(startDate.year, startDate.month, startDate.day + day - 1),
        placeId: place.id,
        latitude: place.latitude,
        longitude: place.longitude,
        category: place.category,
        address: place.address,
        imageUrl: place.imageUrl,
      ));
    }
    if (!used.containsAll(requiredPlaceIds)) {
      throw StateError('AI missed one of your selected places. Please try again.');
    }
    return result;
  }
}
