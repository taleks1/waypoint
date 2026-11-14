import '../../explore/models/explore_place.dart';
import 'itinerary_activity.dart';

/// One numbered candidate. Existing stops retain their document identity;
/// new stops always come from the real place provider.
class ReplanCandidate {
  const ReplanCandidate.existing(ItineraryActivity value, {this.locked = false})
      : activity = value, place = null;
  const ReplanCandidate.newPlace(ExplorePlace value)
      : activity = null, place = value, locked = false;

  final ItineraryActivity? activity;
  final ExplorePlace? place;
  final bool locked;

  String get title => activity?.title ?? place!.name;
  String? get placeId => activity?.placeId ?? place?.id;
  String get category => activity?.category ?? place?.category ?? '';
  double? get latitude => activity?.latitude ?? place?.latitude;
  double? get longitude => activity?.longitude ?? place?.longitude;

  static bool isProtected(ItineraryActivity activity) =>
      activity.visited || activity.reservationId != null ||
      activity.time.isNotEmpty || (activity.placeId ?? '').isEmpty;
}

class ReplanOrder {
  const ReplanOrder({required this.ordered, required this.removed});
  final List<ReplanCandidate> ordered;
  final List<ReplanCandidate> removed;

  static ReplanOrder parse(Object? response, List<ReplanCandidate> candidates,
      {required int maxStops}) {
    if (response is! Map || response['order'] is! List) {
      throw StateError('AI returned an invalid plan. Please try again.');
    }
    final indices = response['order'] as List;
    if (indices.length > maxStops) {
      throw StateError('AI exceeded the daily stop limit. Please try again.');
    }
    final used = <int>{};
    final ordered = <ReplanCandidate>[];
    final lockedBefore = candidates.where((item) => item.locked).toList();
    final placeIds = <String>{};
    for (final value in indices) {
      if (value is! int || value < 1 || value > candidates.length ||
          !used.add(value)) {
        throw StateError('AI returned an unknown or repeated stop. Please try again.');
      }
      final item = candidates[value - 1];
      final placeId = item.placeId;
      // Existing duplicate visits can be intentional. Never introduce a
      // new duplicate location, though.
      if (placeId != null && placeId.isNotEmpty &&
          !placeIds.add(placeId) && item.activity == null) {
        throw StateError('AI repeated a place. Please try again.');
      }
      ordered.add(item);
    }
    final lockedAfter = ordered.where((item) => item.locked).toList();
    if (lockedAfter.length != lockedBefore.length ||
        List.generate(lockedBefore.length,
          (i) => lockedBefore[i] == lockedAfter[i]).contains(false)) {
      throw StateError('AI changed protected stops. Please try again.');
    }
    final removed = <ReplanCandidate>[
      for (var i = 0; i < candidates.length; i++)
        if (candidates[i].activity != null && !used.contains(i + 1)) candidates[i],
    ];
    return ReplanOrder(ordered: List.unmodifiable(ordered),
      removed: List.unmodifiable(removed));
  }
}
