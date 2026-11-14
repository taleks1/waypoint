/// Calendar-day migration for trip edits. Booking dates and already visited
/// places are never moved to pretend that a real event happened on another day.
enum TripActivityEditKind { keep, move, archive }

class TripActivityEdit {
  const TripActivityEdit(this.kind, {this.date, this.reason});
  final TripActivityEditKind kind;
  final DateTime? date;
  final String? reason;
}

class TripEditPlan {
  static DateTime day(DateTime date) => DateTime(date.year, date.month, date.day);

  /// A trip's destination is editable only before its first calendar day.
  static bool canChangeDestination(DateTime startDate, {DateTime? now}) =>
      day(startDate.toLocal()).isAfter(day((now ?? DateTime.now()).toLocal()));

  static int offset(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  static bool sameDay(DateTime a, DateTime b) => offset(a, b) == 0;

  static bool within(DateTime date, DateTime start, DateTime end) =>
      offset(start, date) >= 0 && offset(date, end) >= 0;

  static TripActivityEdit activity({
    required DateTime date,
    required DateTime oldStart,
    required DateTime oldEnd,
    required DateTime newStart,
    required DateTime newEnd,
    required bool destinationChanged,
    required bool visited,
    required bool linkedReservation,
    bool archived = false,
  }) {
    if (archived || linkedReservation) return const TripActivityEdit(TripActivityEditKind.keep);
    if (destinationChanged) {
      return const TripActivityEdit(TripActivityEditKind.archive, reason: 'destinationChanged');
    }
    // Shift planned visits by their day number, not by milliseconds (DST).
    var target = day(date);
    if (!visited && within(date, oldStart, oldEnd)) {
      final index = offset(oldStart, date);
      target = DateTime(newStart.year, newStart.month, newStart.day + index);
    }
    if (!within(target, newStart, newEnd)) {
      return const TripActivityEdit(TripActivityEditKind.archive, reason: 'outsideTripDates');
    }
    return sameDay(target, date)
        ? const TripActivityEdit(TripActivityEditKind.keep)
        : TripActivityEdit(TripActivityEditKind.move, date: target);
  }
}
