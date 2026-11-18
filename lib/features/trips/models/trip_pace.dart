import 'dart:math' as math;

/// Shared daily stop limits for recommendations, AI planning and scheduling.
/// The internal "intensive" identifier is retained for existing trip records.
enum TripPace {
  relaxed(3, 'Relaxed', 'Slow mornings, longer visits and plenty of free time.'),
  balanced(5, 'Balanced', 'Explore the highlights without feeling rushed.'),
  intensive(9, 'Packed', 'Make the most of each day with more stops.');

  const TripPace(this.placesPerDay, this.label, this.description);

  final int placesPerDay;
  final String label;
  final String description;

  static TripPace fromName(String? name) {
    if (name == 'packed') {
      return intensive;
    }
    return values.firstWhere(
      (pace) => pace.name == name,
      orElse: () => balanced,
    );
  }

  /// Keep the existing safety ceiling used when saving a trip's itinerary.
  int placeLimit(int days) => math.min(450, math.max(0, days) * placesPerDay);
}
