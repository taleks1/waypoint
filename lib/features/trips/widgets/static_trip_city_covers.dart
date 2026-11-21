/// Hand-picked, stable trip-cover photographs. These are not used for
/// itinerary activities and never trigger a Places API lookup.
class StaticTripCityCover {
  const StaticTripCityCover.asset(this.assetPath) : imageUrl = null;
  const StaticTripCityCover.network(this.imageUrl, {this.assetPath});

  final String? assetPath;
  final String? imageUrl;
}

/// Only map the intended city and country. A trip to Paris, Texas must not
/// silently show the Eiffel Tower cover for Paris, France.
///
/// Four images are bundled and work offline. Venice and Florence currently
/// use fixed CC0 Wikimedia photographs until local files replace them.
/// See assets/city_covers/README.md for replacement instructions.
StaticTripCityCover? staticTripCityCover(String city, String country) {
  String normalized(String value) => value.trim().toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ');
  final raw = normalized(city);
  final name = raw.split(',').first.trim();
  final nation = normalized(country);
  bool inCountry(List<String> countries) =>
      nation.isEmpty || countries.contains(nation);

  if (const {'rome', 'roma', 'рим'}.contains(name) &&
      inCountry(const ['italy', 'italia', 'италија', 'it'])) {
    return const StaticTripCityCover.asset('assets/city_covers/rome.jpg');
  }
  if (const {'venice', 'venezia', 'венеција'}.contains(name) &&
      inCountry(const ['italy', 'italia', 'италија', 'it'])) {
    return const StaticTripCityCover.network(
      'https://commons.wikimedia.org/wiki/Special:FilePath/'
      'Cruising_the_Grand_Canal%2C_Venice_%2828310053295%29.jpg?width=1280',
      assetPath: 'assets/city_covers/venice.jpg');
  }
  if (const {'florence', 'firenze', 'фиренца'}.contains(name) &&
      inCountry(const ['italy', 'italia', 'италија', 'it'])) {
    return const StaticTripCityCover.network(
      'https://commons.wikimedia.org/wiki/Special:FilePath/'
      'Florence%2C_Italy_%28Unsplash_pRU-VnBVJMQ%29.jpg?width=1280',
      assetPath: 'assets/city_covers/florence.jpg');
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
