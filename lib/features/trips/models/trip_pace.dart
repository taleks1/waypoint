import 'dart:math' as math;

/// Shared limits for recommendations, selection and automatic scheduling.
enum TripPace {
  relaxed(2, 'Relaxed', 'Take your time and enjoy longer stops.'),
  balanced(4, 'Balanced', 'Explore highlights with time to relax.'),
  intensive(5, 'Intensive', 'Fit more sights into each day.');

  const TripPace(this.placesPerDay, this.label, this.description);

  final int placesPerDay;
  final String label;
  final String description;

  static TripPace fromName(String? name) => values.firstWhere(
    (pace) => pace.name == name,
    orElse: () => balanced,
  );

  int placeLimit(int days) => math.min(60, math.max(0, days) * placesPerDay);
}
