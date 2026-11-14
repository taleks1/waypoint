import 'replan_order.dart';
import 'itinerary_activity.dart';

enum WholeTripAction {
  move('Move activities', 'Move only the activities explicitly selected by the traveler.'),
  reorganize('Reorganize itinerary', 'Keep every existing stop. Redistribute flexible stops across the remaining days according to the request.'),
  relax('Make it relaxed', 'Make the remaining days less busy. Redistribute stops and, if necessary, omit only flexible stops.'),
  add('Add places', 'Keep every existing stop on its original day and in its original relative order. Include every selected new place on suitable days.');

  const WholeTripAction(this.label, this.instruction);
  final String label;
  final String instruction;
}

class WholeTripStop {
  const WholeTripStop(this.candidate, this.day, this.position);
  final ReplanCandidate candidate;
  final int day;
  final int position;
}

class WholeTripPlan {
  const WholeTripPlan({required this.stops, required this.removed});
  final List<WholeTripStop> stops;
  final List<ReplanCandidate> removed;

  static int dayNumber(DateTime start, DateTime date) =>
      DateTime.utc(date.year, date.month, date.day)
          .difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1;

  static DateTime dateFor(DateTime start, int day) =>
      DateTime(start.year, start.month, start.day + day - 1);

  static List<ReplanCandidate> onDay(List<ReplanCandidate> before,
      DateTime start, int day) => before.where((item) =>
        dayNumber(start, item.activity!.date) == day).toList()
      ..sort((a, b) => ItineraryActivity.compareOrder(a.activity!, b.activity!));

  List<WholeTripStop> stopsOnDay(int day) =>
      stops.where((stop) => stop.day == day).toList();

  int get addedCount => stops.where((stop) => stop.candidate.activity == null).length;

  int movedCount(DateTime start) => stops.where((stop) {
    final activity = stop.candidate.activity;
    return activity != null && dayNumber(start, activity.date) != stop.day;
  }).length;

  List<int> changedDays(List<ReplanCandidate> before, DateTime start,
      int firstDay, int lastDay) => [
    for (var day = firstDay; day <= lastDay; day++)
      if (!ReplanOrder.sameOrder(onDay(before, start, day),
          stopsOnDay(day).map((stop) => stop.candidate).toList())) day,
  ];

  /// Exact moves are built from the user's choice, not guessed by Gemini.
  static WholeTripPlan moveSelected(List<ReplanCandidate> before, {
    required DateTime start, required int firstDay, required int lastDay,
    required Set<String> activityIds, required int targetDay,
    Map<int, String> dayCities = const {},
  }) {
    if (targetDay < firstDay || targetDay > lastDay || activityIds.isEmpty) {
      throw StateError('Choose activities and an available destination day.');
    }
    final selected = before.where((item) => activityIds.contains(item.activity?.id)).toList();
    if (selected.length != activityIds.length || selected.any((item) =>
        item.locked || item.activity == null ||
        dayNumber(start, item.activity!.date) == targetDay)) {
      throw StateError('Choose flexible activities from another day.');
    }
    if (selected.any((item) => dayCities[dayNumber(start, item.activity!.date)] != dayCities[targetDay])) {
      throw StateError('Activities can only move to another day in the same city.');
    }
    final stops = <WholeTripStop>[];
    for (var day = firstDay; day <= lastDay; day++) {
      final items = onDay(before, start, day)
          .where((item) => !activityIds.contains(item.activity!.id)).toList();
      if (day == targetDay) items.addAll(selected);
      for (var i = 0; i < items.length; i++) {
        stops.add(WholeTripStop(items[i], day, i));
      }
    }
    return WholeTripPlan(stops: List.unmodifiable(stops), removed: const []);
  }

  /// AI assigns only NEW places. Existing days/order are assembled locally.
  /// This avoids rejecting or losing existing activities due to a model
  /// response that rewrites an entire itinerary.
  static WholeTripPlan addSelected(List<ReplanCandidate> before,
      List<ReplanCandidate> added, {
    required DateTime start, required int firstDay, required int lastDay,
    required Object? assignments,
    Set<int>? allowedDays,
  }) {
    if (added.isEmpty || added.any((item) => item.activity != null ||
        item.placeId == null || item.placeId!.isEmpty)) {
      throw StateError('Choose new places to add.');
    }
    final ids = before.map((item) => item.placeId).whereType<String>().toSet();
    for (final item in added) {
      if (!ids.add(item.placeId!)) {
        throw StateError('A selected place is already in your itinerary.');
      }
    }
    if (assignments is! Map || assignments['stops'] is! List) {
      throw StateError('AI returned invalid day suggestions.');
    }
    final byDay = <int, List<ReplanCandidate>>{};
    final used = <int>{};
    for (final entry in assignments['stops'] as List) {
      if (entry is! Map || entry['day'] is! int || entry['number'] is! int) {
        throw StateError('AI returned an invalid place assignment.');
      }
      final day = entry['day'] as int;
      final number = entry['number'] as int;
      if (day < firstDay || day > lastDay || number < 1 ||
          number > added.length || !used.add(number) ||
          (allowedDays != null && !allowedDays.contains(day))) {
        throw StateError('AI returned an unavailable day or duplicate place.');
      }
      byDay.putIfAbsent(day, () => []).add(added[number - 1]);
    }
    if (used.length != added.length) {
      throw StateError('AI did not assign every selected place. Try again or choose a day.');
    }
    final stops = <WholeTripStop>[];
    for (var day = firstDay; day <= lastDay; day++) {
      final items = [...onDay(before, start, day), ...?byDay[day]];
      for (var i = 0; i < items.length; i++) {
        stops.add(WholeTripStop(items[i], day, i));
      }
    }
    return WholeTripPlan(stops: List.unmodifiable(stops), removed: const []);
  }

  /// Validate all assignments before preview. Numbers are candidate indices,
  /// not new places, dates, names, or IDs generated by the model.
  static WholeTripPlan parse(Object? response, List<ReplanCandidate> candidates, {
    required DateTime start, required int firstDay, required int lastDay,
    required WholeTripAction action,
    Map<int, String> dayCities = const {},
  }) {
    if (response is! Map || response['stops'] is! List) {
      throw StateError('AI returned an invalid trip plan.');
    }
    final entries = response['stops'] as List;
    final used = <int>{};
    final stops = <WholeTripStop>[];
    final positions = <int, int>{};
    var previousDay = firstDay;
    for (final entry in entries) {
      if (entry is! Map || entry['day'] is! int || entry['number'] is! int) {
        throw StateError('AI returned an invalid stop.');
      }
      final day = entry['day'] as int;
      final number = entry['number'] as int;
      if (day < firstDay || day > lastDay || day < previousDay ||
          number < 1 || number > candidates.length || !used.add(number)) {
        throw StateError('AI returned an invalid day or repeated stop.');
      }
      final item = candidates[number - 1];
      if (item.activity != null && dayCities[dayNumber(start, item.activity!.date)] != dayCities[day]) {
        throw StateError('AI moved an activity to a different city. Try again.');
      }
      if (item.locked && dayNumber(start, item.activity!.date) != day) {
        throw StateError('AI moved a protected activity to another day.');
      }
      if (action == WholeTripAction.add && item.activity != null &&
          dayNumber(start, item.activity!.date) != day) {
        throw StateError('AI moved an existing activity while adding places.');
      }
      final position = positions[day] ?? 0;
      stops.add(WholeTripStop(item, day, position));
      positions[day] = position + 1;
      previousDay = day;
    }
    final removed = <ReplanCandidate>[];
    for (var i = 0; i < candidates.length; i++) {
      final item = candidates[i];
      if (used.contains(i + 1)) continue;
      if (item.locked || item.activity == null || action != WholeTripAction.relax) {
        throw StateError('AI omitted a required stop. Try again.');
      }
      removed.add(item);
    }
    for (var day = firstDay; day <= lastDay; day++) {
      final original = candidates.where((item) => item.locked &&
        dayNumber(start, item.activity!.date) == day).toList();
      final proposed = stops.where((stop) => stop.day == day && stop.candidate.locked)
          .map((stop) => stop.candidate).toList();
      if (!ReplanOrder.sameOrder(original, proposed)) {
        throw StateError('AI changed the order of protected activities.');
      }
      if (action == WholeTripAction.add) {
        final existing = candidates.where((item) => item.activity != null &&
          dayNumber(start, item.activity!.date) == day).toList();
        final retained = stops.where((stop) => stop.day == day && stop.candidate.activity != null)
            .map((stop) => stop.candidate).toList();
        if (!ReplanOrder.sameOrder(existing, retained)) {
          throw StateError('AI reordered your existing activities while adding places.');
        }
      }
    }
    if (action != WholeTripAction.add &&
        stops.any((stop) => stop.candidate.activity == null)) {
      throw StateError('AI added unrequested places.');
    }
    return WholeTripPlan(stops: List.unmodifiable(stops), removed: List.unmodifiable(removed));
  }
}
