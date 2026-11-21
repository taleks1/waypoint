/// Fixed, bundled photos used only for trip city covers.
/// Itinerary photos and all other cities still use the live providers.
class StaticTripCityCover {
  const StaticTripCityCover.asset(this.assetPath);

  final String assetPath;
}

/// Match both city and country to avoid using Paris, France for Paris, Texas.
StaticTripCityCover? staticTripCityCover(String city, String country) {
  String normalized(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final name = normalized(city).split(',').first.trim();
  final nation = normalized(country);
  bool inCountry(List<String> countries) =>
      nation.isEmpty || countries.contains(nation);

  if (const {'rome', 'roma', 'рим'}.contains(name) &&
      inCountry(const ['italy', 'italia', 'италија', 'it'])) {
    return const StaticTripCityCover.asset('assets/city_covers/rome.jpg');
  }
  if (const {'venice', 'venezia', 'венеција'}.contains(name) &&
      inCountry(const ['italy', 'italia', 'италија', 'it'])) {
    return const StaticTripCityCover.asset('assets/city_covers/venice.jpg');
  }
  if (const {'florence', 'firenze', 'фиренца'}.contains(name) &&
      inCountry(const ['italy', 'italia', 'италија', 'it'])) {
    return const StaticTripCityCover.asset('assets/city_covers/florence.jpg');
  }
  if (const {'paris', 'париз'}.contains(name) &&
      inCountry(const ['france', 'франција', 'fr'])) {
    return const StaticTripCityCover.asset('assets/city_covers/paris.jpg');
  }
  if (const {'barcelona', 'барселона'}.contains(name) &&
      inCountry(const ['spain', 'españa', 'es', 'шпанија'])) {
    return const StaticTripCityCover.asset('assets/city_covers/barcelona.jpg');
  }
  if (const {'new york', 'new york city', 'nyc', 'њујорк', 'нјујорк'}.contains(name) &&
      inCountry(const ['united states', 'united states of america', 'usa',
          'us', 'сад', 'соединети американски држави'])) {
    return const StaticTripCityCover.asset('assets/city_covers/new_york.jpg');
  }
  return null;
}
