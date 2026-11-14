import '../../explore/models/explore_place.dart';
import 'itinerary_activity.dart';

enum ReplanAction {
  replace('Replace a place', 'Replace exactly the selected stop with one new suitable place. Keep all other stops in their original order and insert the replacement in the same slot.'),
  add('Add a place', 'Add exactly one new suitable place. Keep all existing stops in their original relative order.'),
  optimize('Optimize route', 'Reorder the existing stops to reduce travel. Do not add or remove any stops.'),
  relax('Make it relaxed', 'Remove at least one flexible stop, retain protected stops, and do not add any stops.'),
  custom('Something else', 'Follow the requested changes while preserving protected activities.');

  const ReplanAction(this.label, this.instruction);
  final String label;
  final String instruction;
}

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

  static ReplanOrder fromSelection({
    required List<ReplanCandidate> before, required ExplorePlace place,
    required ReplanAction action, String? replacementId,
  }) {
    if (place.id.isEmpty || place.name.isEmpty ||
        before.any((item) => item.placeId == place.id)) {
      throw StateError('Choose a different place.');
    }
    final ordered = [...before];
    final removed = <ReplanCandidate>[];
    final item = ReplanCandidate.newPlace(place);
    if (action == ReplanAction.add) {
      ordered.add(item);
    } else if (action == ReplanAction.replace) {
      final index = before.indexWhere((item) => item.activity?.id == replacementId);
      if (index < 0 || before[index].locked) {
        throw StateError('Choose a flexible place to replace.');
      }
      removed.add(ordered[index]);
      ordered[index] = item;
    } else {
      throw ArgumentError('Choose add or replace.');
    }
    final result = ReplanOrder(ordered: List.unmodifiable(ordered),
      removed: List.unmodifiable(removed));
    result.validateAction(action, before, replacementId: replacementId);
    return result;
  }

  List<ReplanCandidate> get added =>
      ordered.where((item) => item.activity == null).toList();

  bool hasChanges(List<ReplanCandidate> before) =>
      added.isNotEmpty || removed.isNotEmpty ||
      !sameOrder(before, ordered);

  static bool sameOrder(List<ReplanCandidate> a, List<ReplanCandidate> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i].activity?.id == b[i].activity?.id)
          .every((same) => same);

  /// Validate the explicit action, not just the shape of the model response.
  void validateAction(ReplanAction action, List<ReplanCandidate> before,
      {String? replacementId}) {
    final retained = ordered.where((item) => item.activity != null).toList();
    switch (action) {
      case ReplanAction.replace:
        final index = before.indexWhere((item) => item.activity?.id == replacementId);
        if (index < 0 || before[index].locked || removed.length != 1 ||
            removed.single.activity?.id != replacementId || added.length != 1 ||
            ordered.length != before.length || ordered[index].activity != null ||
            !sameOrder(before.where((item) => item.activity?.id != replacementId).toList(), retained)) {
          throw StateError('AI did not replace exactly the selected place. Try again.');
        }
      case ReplanAction.add:
        if (added.length != 1 || removed.isNotEmpty || !sameOrder(before, retained)) {
          throw StateError('AI did not add exactly one place while keeping your plan. Try again.');
        }
      case ReplanAction.optimize:
        if (added.isNotEmpty || removed.isNotEmpty) {
          throw StateError('AI changed your places instead of only their order. Try again.');
        }
      case ReplanAction.relax:
        if (added.isNotEmpty || removed.isEmpty) {
          throw StateError('AI did not make the day less busy. Try again.');
        }
      case ReplanAction.custom:
        break;
    }
  }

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
