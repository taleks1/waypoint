/// Bundled trip covers must be selected before any image API is called.
/// Other destinations continue to use the live photo providers.
class StaticTripCityCover {
  const StaticTripCityCover.asset(this.assetPath);

  final String assetPath;
}

/// Match the *actual city* and country (or ISO country code) rather than
/// the trip's custom title. Paris, Texas must never show Paris, France.
StaticTripCityCover? staticTripCityCover(
  String city,
  String country, {
  String countryCode = '',
}) {
  String normalized(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  final name = normalized(city).split(',').first.trim();
  final nation = normalized(country);
  final code = normalized(countryCode);

  bool inCountry(Set<String> countries, Set<String> isoCodes) {
    if (code.isNotEmpty) return isoCodes.contains(code);
    return nation.isEmpty || countries.contains(nation);
  }

  const italy = {'italy', 'italia', 'италија'};
  const greece = {'greece', 'hellas', 'ellada', 'грција', 'ελλάδα'};
  const france = {'france', 'франција'};
  const spain = {'spain', 'españa', 'шпанија'};
  const usa = {
    'united states', 'united states of america', 'usa',
    'сад', 'соединети американски држави',
  };
  const japan = {'japan', 'nihon', 'јапонија', '日本'};
  const uk = {
    'united kingdom', 'great britain', 'england', 'uk',
    'велика британија', 'обединето кралство',
  };
  const netherlands = {
    'netherlands', 'the netherlands', 'nederland',
    'холандија', 'нидерландија',
  };
  const uae = {
    'united arab emirates', 'uae', 'обединети арапски емирати',
  };

  if (const {'rome', 'roma', 'рим'}.contains(name) &&
      inCountry(italy, const {'it'})) {
    return const StaticTripCityCover.asset('assets/city_covers/rome.jpg');
  }
  if (const {'venice', 'venezia', 'венеција'}.contains(name) &&
      inCountry(italy, const {'it'})) {
    return const StaticTripCityCover.asset('assets/city_covers/venice.jpg');
  }
  if (const {'florence', 'firenze', 'фиренца'}.contains(name) &&
      inCountry(italy, const {'it'})) {
    return const StaticTripCityCover.asset('assets/city_covers/florence.jpg');
  }
  if (const {'paris', 'париз'}.contains(name) &&
      inCountry(france, const {'fr'})) {
    return const StaticTripCityCover.asset('assets/city_covers/paris.jpg');
  }
  if (const {'barcelona', 'барселона'}.contains(name) &&
      inCountry(spain, const {'es'})) {
    return const StaticTripCityCover.asset('assets/city_covers/barcelona.jpg');
  }
  if (const {'new york', 'new york city', 'nyc', 'њујорк', 'нјујорк'}.contains(name) &&
      inCountry(usa, const {'us'})) {
    return const StaticTripCityCover.asset('assets/city_covers/new_york.jpg');
  }

  // These photographs are already bundled for Popular Destinations. Reuse
  // the same local images for trips instead of requesting another photo.
  if (const {'santorini', 'thira', 'thíra', 'санторини', 'σαντορίνη'}.contains(name) &&
      inCountry(greece, const {'gr'})) {
    return const StaticTripCityCover.asset('assets/images/1.jpg');
  }
  if (const {'tokyo', 'tōkyō', 'токио', '東京'}.contains(name) &&
      inCountry(japan, const {'jp'})) {
    return const StaticTripCityCover.asset('assets/images/66.jpg');
  }
  if (const {'london', 'лондон'}.contains(name) &&
      inCountry(uk, const {'gb'})) {
    return const StaticTripCityCover.asset('assets/images/8.jpg');
  }
  if (const {'amsterdam', 'амстердам'}.contains(name) &&
      inCountry(netherlands, const {'nl'})) {
    return const StaticTripCityCover.asset('assets/images/7.jpg');
  }
  if (const {'dubai', 'дубаи', 'دبي'}.contains(name) &&
      inCountry(uae, const {'ae'})) {
    return const StaticTripCityCover.asset('assets/images/9.jpg');
  }
  return null;
}
