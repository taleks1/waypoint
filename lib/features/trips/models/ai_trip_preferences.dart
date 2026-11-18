/// Parsed user preferences, not an AI-generated list of places.
class AiTripPreferences {
  const AiTripPreferences({
    this.destination,
    this.destinations = const [],
    this.startDate,
    this.endDate,
    this.durationDays,
    this.travelers,
    this.budget,
    this.currency,
    this.interests = const [],
    this.travelStyle,
  });

  final String? destination;
  final List<String> destinations;

  List<String> get requestedDestinations => destinations.isNotEmpty
      ? destinations : (destination == null ? const [] : [destination!]);
  final DateTime? startDate;
  final DateTime? endDate;
  final int? durationDays;
  final int? travelers;
  final double? budget;
  final String? currency;
  final List<String> interests;
  final String? travelStyle;

  /// Dates are counted inclusively, using calendar days rather than elapsed
  /// hours so daylight-saving changes do not affect trip length.
  static int daysBetween(DateTime start, DateTime end) =>
      DateTime.utc(end.year, end.month, end.day)
          .difference(DateTime.utc(start.year, start.month, start.day))
          .inDays + 1;

  static DateTime endForDuration(DateTime start, int days) =>
      DateTime(start.year, start.month, start.day + days - 1);

  /// Indices correspond to the existing Create Trip wizard. Known values
  /// have already been confirmed in the AI review dialog.
  List<int> remainingWizardSteps({required bool destinationResolved}) => [
    if (!destinationResolved) 0,
    if (startDate == null || endDate == null) 1,
    if (travelers == null) 2,
    if (interests.isEmpty) 3,
    if (travelStyle == null) 7, // Choose the travel pace.
    if (budget == null || currency == null) 8, // Optional budget.
    4, // Review real recommended places.
    5, // Confirm how to build the itinerary.
  ];

  static const allowedInterests = [
    'History', 'Food', 'Museums', 'Nature', 'Shopping', 'Nightlife',
    'Art', 'Beaches', 'Cafes', 'Photography', 'Entertainment',
  ];
  static const allowedCurrencies = ['EUR', 'USD', 'GBP', 'MKD', 'CHF',
    'CAD', 'AUD', 'JPY', 'TRY', 'RSD', 'ALL', 'BGN', 'PLN', 'CZK', 'HUF',
    'SEK', 'NOK', 'DKK', 'RON', 'AED', 'INR', 'CNY'];

  static DateTime? _date(Object? value) {
    if (value is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    final parts = value.split('-').map(int.parse).toList();
    final date = DateTime(parts[0], parts[1], parts[2]);
    if (date.year != parts[0] || date.month != parts[1] ||
        date.day != parts[2]) {
      return null;
    }
    return date;
  }

  static int? _integer(Object? value, int min, int max) =>
      value is int && value >= min && value <= max ? value : null;

  factory AiTripPreferences.fromJson(Map<String, dynamic> json, {DateTime? now}) {
    final destination = json['destination'];
    final rawCities = json['destinations'];
    final cities = rawCities is List ? rawCities.whereType<String>()
        .map((item) => item.trim()).where((item) => item.isNotEmpty).toSet().take(5).toList()
        : <String>[];
    final today = now ?? DateTime.now();
    final firstDay = DateTime(today.year, today.month, today.day);
    final start = _date(json['startDate']);
    final end = _date(json['endDate']);
    var validStart = start != null && !start.isBefore(firstDay) ? start : null;
    final duration = _integer(json['durationDays'], 1, 60);
    DateTime? validEnd;
    if (validStart != null && end != null && !end.isBefore(validStart)) {
      if (duration == null || daysBetween(validStart, end) == duration) {
        validEnd = end;
      } else {
        // Conflicting dates and duration: ask the user to choose a start.
        validStart = null;
      }
    } else if (duration != null && validStart != null && end == null) {
      validEnd = endForDuration(validStart, duration);
    } else if (duration != null && start == null && end != null) {
      final candidate = DateTime(end.year, end.month, end.day - duration + 1);
      if (!candidate.isBefore(firstDay)) {
        validStart = candidate;
        validEnd = end;
      }
    }
    final amount = json['budget'];
    final currency = json['currency'];
    final style = json['travelStyle'];
    final interests = json['interests'];
    return AiTripPreferences(
      destination: cities.isNotEmpty ? cities.first : destination is String && destination.trim().isNotEmpty
          ? destination.trim() : null,
      destinations: cities,
      startDate: validStart,
      endDate: validEnd,
      durationDays: duration,
      travelers: _integer(json['travelers'], 1, 20),
      budget: amount is num && amount.isFinite && amount > 0 && amount <= 10000000
          ? amount.toDouble() : null,
      currency: currency is String && allowedCurrencies.contains(currency)
          ? currency : null,
      interests: interests is List
          ? interests.whereType<String>().where(allowedInterests.contains).toSet().toList()
          : const [],
      travelStyle: style == 'packed' ? 'intensive'
          : style is String && ['relaxed', 'balanced', 'intensive'].contains(style)
              ? style : null,
    );
  }

  AiTripPreferences withBudgetCurrency(String currency) => AiTripPreferences(
    destination: destination, destinations: destinations, startDate: startDate, endDate: endDate,
    durationDays: durationDays, travelers: travelers, interests: interests,
    travelStyle: travelStyle, budget: budget, currency: currency,
  );

  AiTripPreferences withoutBudget() => AiTripPreferences(
    destination: destination, destinations: destinations, startDate: startDate, endDate: endDate,
    durationDays: durationDays, travelers: travelers, interests: interests,
    travelStyle: travelStyle,
  );
}
