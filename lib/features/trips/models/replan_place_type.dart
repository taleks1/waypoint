enum ReplanPlaceType {
  automatic('Auto'), nightclub('Nightclubs'), bar('Bars'),
  restaurant('Restaurants'), cafe('Cafés'), museum('Museums'),
  beach('Beaches'), park('Parks'), shopping('Shopping'),
  attraction('Attractions'), any('Any place');

  const ReplanPlaceType(this.label);
  final String label;

  List<String> get categories => switch (this) {
    nightclub => ['adult.nightclub'],
    bar => ['catering.bar', 'catering.pub'],
    restaurant => ['catering.restaurant'],
    cafe => ['catering.cafe'],
    museum => ['entertainment.museum', 'entertainment.culture.gallery'],
    beach => ['beach'],
    park => ['leisure.park'],
    shopping => ['commercial.shopping_mall', 'commercial.marketplace', 'commercial.clothing'],
    attraction => ['tourism.sights', 'tourism.attraction', 'heritage'],
    _ => ['tourism.sights', 'tourism.attraction', 'entertainment.museum',
      'catering.restaurant', 'catering.cafe', 'catering.bar',
      'adult.nightclub', 'leisure.park', 'beach'],
  };

  String? get displayCategory => switch (this) {
    nightclub => 'Nightclub', bar => 'Bar', restaurant => 'Restaurant',
    cafe => 'Cafe', museum => 'Museum / Gallery', beach => 'Beach',
    park => 'Park', shopping => 'Shopping', attraction => 'Attraction',
    _ => null,
  };

  static ReplanPlaceType? infer(String request) {
    final rules = <(ReplanPlaceType, String)>[
      (nightclub, r'\b(night\s*clubs?|clubs?|discos?|clubbing|klub\w*|diskotek\w*)\b|клуб|дискотек'),
      (bar, r'\b(bars?|pubs?|cocktails?)\b|бар|паб'),
      (restaurant, r'\b(restaurants?|seafood|dinner|lunch|food|restoran\w*)\b|ресторан|храна'),
      (cafe, r'\b(caf[eé]s?|coffee|kafe\w*)\b|кафе'),
      (museum, r'\b(museums?|galler(?:y|ies)|muzej\w*)\b|музеј|галери'),
      (beach, r'\b(beach(?:es)?|plaza|plazha)\b|плажа'),
      (park, r'\b(parks?|gardens?)\b|парк'),
      (shopping, r'\b(shopping|malls?|shops?)\b|шопинг'),
    ];
    final matches = rules.where((rule) => RegExp(rule.$2,
      caseSensitive: false).hasMatch(request)).toList();
    return matches.length == 1 ? matches.single.$1 : null;
  }
}
