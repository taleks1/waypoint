import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/services/google_place_popularity_ranker.dart';

Map<String, dynamic> place(String id, int? count, double? rating) => {
  'id': id,
  'name': id,
  if (count != null) 'ratingCount': count,
  if (rating != null) 'rating': rating,
};

void main() {
  test('prioritizes well-reviewed popular landmarks over tiny venues', () {
    final ranked = GooglePlacePopularityRanker.rank([
      place('tiny', 6, 5.0),
      place('colosseum', 50000, 4.7),
      place('historic', 2500, 4.6),
    ]);
    expect(ranked.map((row) => row['id']).first, 'colosseum');
    expect(ranked.map((row) => row['id']).last, 'tiny');
  });

  test('discounts poor ratings even with many reviews', () {
    final ranked = GooglePlacePopularityRanker.rank([
      place('poor', 2000, 1.0),
      place('excellent', 2000, 4.8),
    ]);
    expect(ranked.first['id'], 'excellent');
  });

  test('retains original Google relevance order if reviews are unavailable', () {
    final original = [place('first', null, null), place('second', null, null)];
    final ranked = GooglePlacePopularityRanker.rank(original);
    expect(ranked.map((row) => row['id']), ['first', 'second']);
    expect(original.map((row) => row['id']), ['first', 'second']);
  });

  test('does not discard or duplicate Google Place IDs', () {
    final source = [
      place('a', 4, 4.5),
      place('b', 500, 4.5),
      place('c', 100, null),
    ];
    final ranked = GooglePlacePopularityRanker.rank(source);
    expect(ranked.map((row) => row['id']).toSet(), {'a', 'b', 'c'});
    expect(ranked.length, source.length);
  });
}
