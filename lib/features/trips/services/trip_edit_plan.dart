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

  /// Keep historical travel dates fixed and prevent future trips from
  /// being moved into the past. Ongoing trips can only extend their return.
  static String? dateEditError({
    required DateTime oldStart,
    required DateTime oldEnd,
    required DateTime newStart,
    required DateTime newEnd,
    DateTime? now,
  }) {
    final today = day((now ?? DateTime.now()).toLocal());
    final start = day(newStart);
    final end = day(newEnd);
    if (end.isBefore(start)) {
      return 'Return date cannot be before departure date.';
    }
    if (day(oldEnd).isBefore(today)) {
      return sameDay(start, oldStart) && sameDay(end, oldEnd)
          ? null : 'Past trips cannot be rescheduled.';
    }
    if (day(oldStart).isAfter(today)) {
      return start.isAfter(today) ? null
          : 'Choose a future departure date.';
    }
    if (!sameDay(start, oldStart)) {
      return 'Departure is locked once the trip starts.';
    }
    if (end.isBefore(day(oldEnd))) {
      return 'An ongoing trip can only extend its return date.';
    }
    return null;
  }

  /// Extra ordinal days, excluding days that have already started.
  static List<DateTime> addedDays({
    required DateTime oldStart, required DateTime oldEnd,
    required DateTime newStart, required DateTime newEnd, DateTime? now,
  }) {
    final previousDays = offset(oldStart, oldEnd) + 1;
    final nextDays = offset(newStart, newEnd) + 1;
    final today = day(now ?? DateTime.now());
    return [
      for (var i = previousDays; i < nextDays; i++)
        if (DateTime(newStart.year, newStart.month, newStart.day + i).isAfter(today))
          DateTime(newStart.year, newStart.month, newStart.day + i),
    ];
  }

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
