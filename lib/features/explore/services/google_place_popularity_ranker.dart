import 'dart:math' as math;

/// Order already-fetched Google Places Text Search results by a blend of
/// prominence and the provider's original relevance order.
///
/// Search results have already passed the platform's type, country and
/// distance checks. This does not make new API calls and is never stored.
/// Google rating count is a popularity proxy, not a verified visitor count.
class GooglePlacePopularityRanker {
  const GooglePlacePopularityRanker._();

  static double _score(Map<String, dynamic> place, int providerIndex) {
    final count = ((place['ratingCount'] as num?)?.toInt() ?? 0).clamp(0, 100000000);
    final rating = ((place['rating'] as num?)?.toDouble() ?? 0)
        .clamp(0.0, 5.0);
    // Lower-confidence ratings pull toward a neutral 4.0. A famous place
    // with substantial reviews should outrank a scarcely-reviewed venue.
    final adjustedRating = rating == 0
        ? 4.0
        : ((rating * count) + 4.0 * 100) / (count + 100);
    final prominence = math.log(count + 1) * 1.6 +
        (adjustedRating - 4.0) * 3.0;
    // A relevance penalty prevents a highly-reviewed but less relevant
    // business from jumping arbitrarily far above Google's first results.
    return prominence - providerIndex * 0.32;
  }

  static List<Map<String, dynamic>> rank(
      List<Map<String, dynamic>> providerResults) {
    if (providerResults.length < 2) return [...providerResults];
    final indexed = [
      for (var i = 0; i < providerResults.length; i++)
        (place: providerResults[i], index: i),
    ];
    indexed.sort((a, b) {
      final difference = _score(b.place, b.index)
          .compareTo(_score(a.place, a.index));
      return difference != 0 ? difference
          : a.index.compareTo(b.index);
    });
    return [for (final item in indexed) item.place];
  }
}
