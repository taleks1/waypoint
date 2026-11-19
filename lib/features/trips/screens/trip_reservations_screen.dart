import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/widgets/waypoint_time_picker.dart';
import '../../../shared/widgets/waypoint_action_dialog.dart';
import '../models/trip.dart';
import '../models/trip_reservation.dart';
import '../models/intercity_leg.dart';
import '../services/trip_reservation_service.dart';
import '../widgets/trip_expense_sheet.dart';
import '../widgets/airport_picker.dart';
import '../widgets/reservation_summary.dart';
import '../widgets/trip_currency_picker.dart';
import '../services/trip_budget_settings_service.dart';
import '../services/ai_trip_planner_service.dart';
import '../services/reservation_import_service.dart';
import '../services/airport_catalog.dart';
import '../services/airline_catalog.dart';
import '../widgets/airline_autocomplete_field.dart';
import '../services/reservation_place_lookup.dart';
import '../widgets/reservation_place_autocomplete_field.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);
const _muted = Color(0xFF527487);
const _background = Color(0xFFF8FAFB);
const _border = Color(0xFFE0EBEF);

IconData reservationIcon(ReservationType type) => switch (type) {
  ReservationType.flight => Icons.flight_outlined,
  ReservationType.accommodation => Icons.hotel_outlined,
  ReservationType.trainBus => Icons.directions_railway_outlined,
  ReservationType.carRental => Icons.directions_car_outlined,
  ReservationType.taxi => Icons.local_taxi_outlined,
  ReservationType.otherTransport => Icons.directions_transit_outlined,
  ReservationType.restaurant => Icons.restaurant_outlined,
  ReservationType.activity => Icons.confirmation_number_outlined,
  ReservationType.other => Icons.bookmark_border_rounded,
};

String _dateLabel(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);

String _when(BuildContext context, TripReservation booking) {
  final end = booking.endDate;
  final start = _dateLabel(context, booking.date);
  final first = booking.startTime.isEmpty
      ? start
      : '$start · ${booking.startTime}';
  if (end == null && booking.endTime.isEmpty) return first;
  final last =
      end == null ||
          TripReservation.dayKey(end) == TripReservation.dayKey(booking.date)
      ? booking.endTime
      : '${_dateLabel(context, end)}${booking.endTime.isEmpty ? '' : ' · ${booking.endTime}'}';
  return last.isEmpty ? first : '$first → $last';
}

class TripReservationsScreen extends StatefulWidget {
  const TripReservationsScreen({
    super.key,
    required this.trip,
    this.options = false,
  });

  final Trip trip;
  final bool options;

  @override
  State<TripReservationsScreen> createState() => _TripReservationsScreenState();
}

class _TripReservationsScreenState extends State<TripReservationsScreen> {
  final _service = TripReservationService();
  late final Stream<List<TripReservation>> _bookings;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _expenses;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _tripStream;

  @override
  void initState() {
    super.initState();
    _bookings = _service.watch(widget.trip.id, options: widget.options);
    _expenses = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.trip.id)
        .collection('expenses')
        .snapshots();
    _tripStream = FirebaseFirestore.instance
        .collection('trips')
        .doc(widget.trip.id)
        .snapshots();
  }

  Future<void> _edit(Trip trip, [TripReservation? booking]) async {
    if (!trip.canEdit) return;
    ReservationType? type;
    if (booking == null && !widget.options) {
      type = await showModalBottomSheet<ReservationType>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Quick add',
                  style: TextStyle(
                    color: _dark,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'What would you like to add?',
                  style: TextStyle(color: _muted),
                ),
                const SizedBox(height: 12),
                for (final item in ReservationType.values)
                  ListTile(
                    leading: Icon(reservationIcon(item), color: _teal),
                    title: Text(
                      item.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pop(sheet, item),
                  ),
              ],
            ),
          ),
        ),
      );
      if (!mounted || type == null) return;
    }
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ReservationEditorScreen(
          trip: trip,
          booking: booking,
          initialType: type,
          optionMode: widget.options,
        ),
      ),
    );
  }

  Future<void> _confirm(Trip trip, TripReservation option) async {
    if (!trip.canEdit) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ReservationEditorScreen(
          trip: trip,
          draft: option,
          sourceOptionId: option.id,
        ),
      ),
    );
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reservation added to My reservations.')),
      );
    }
  }

  Future<void> _delete(Trip trip, TripReservation booking) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => WaypointActionDialog(
        icon: Icons.delete_outline_rounded,
        destructive: true,
        title: widget.options ? 'Remove saved option?' : 'Delete reservation?',
        description: widget.options
            ? 'The shortlisted travel option will be removed. '
                  'Your other reservations will stay unchanged.'
            : 'This reservation and its linked itinerary entry will be removed. '
                  'Recorded expenses will not be deleted.',
        primaryLabel: widget.options ? 'Remove option' : 'Delete',
        onCancel: () => Navigator.pop(dialogContext, false),
        onConfirm: () => Navigator.pop(dialogContext, true),
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      if (widget.options) {
        await _service.deleteOption(trip.id, booking.id);
      } else {
        await _service.delete(trip.id, booking);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.options ? 'Option removed.' : 'Reservation deleted.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.options
                  ? 'Could not remove option.'
                  : 'Could not delete reservation.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _openLink(String value) async {
    if (!TripReservation.validUrl(value) || value.isEmpty) return;
    try {
      if (await launchUrl(
        Uri.parse(value),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // Report unavailable links below.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open booking link.')),
      );
    }
  }

  Widget _detail(String label, String value) => value.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 100,
                child: Text(
                  label,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SelectableText(
                  value,
                  style: const TextStyle(
                    color: _dark,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );

  Widget _card(
    Trip trip,
    TripReservation booking, {
    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses = const [],
    bool expensesLoaded = false,
  }) {
    final linked = expenses
        .where((expense) => isReservationExpense(expense.data(), booking.id))
        .toList();
    final totals = reservationExpenseTotals(
      linked.map((expense) => expense.data()),
      booking.id,
    );
    final route = [
      booking.from,
      booking.to,
    ].where((v) => v.isNotEmpty).join(' → ');
    final needsReview =
        booking.outsideTripDates(trip.startDate, trip.endDate) ||
        (booking.intercity &&
            !IntercityLeg.forSchedule(
              trip.citySchedule,
              trip.startDate,
            ).any((leg) => leg.matches(booking)));
    return Card(
      key: ValueKey(booking.id),
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(reservationIcon(booking.type), color: _teal, size: 23),
        title: Text(
          booking.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _dark,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.options ? 'Not booked · ' : ''}${booking.type.label} · ${_when(context, booking)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
              if (!widget.options && needsReview)
                const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFF9A5B12),
                      size: 14,
                    ),
                    SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Check route or dates',
                        maxLines: 1,
                        style: TextStyle(
                          color: Color(0xFF9A5B12),
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        children: [
          const Divider(height: 1, color: _border),
          if (booking.type == ReservationType.flight ||
              booking.type == ReservationType.accommodation)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 9, 0, 8),
              child: ReservationSummary(booking: booking),
            ),
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (route.isNotEmpty && booking.type != ReservationType.flight)
                  _detail('Route', route),
                if (booking.type != ReservationType.flight)
                  _detail('Provider', booking.provider),
                if (booking.type == ReservationType.flight) ...[
                  // Provider and flight number already appear in the compact
                  // flight summary above; don't repeat them here.
                  _detail('Departure terminal', booking.departureTerminal),
                  _detail('Arrival terminal', booking.arrivalTerminal),
                ],
                _detail('Address / meeting point', booking.address),
                _detail('Notes', booking.notes),
                if (!widget.options &&
                    trip.canReadExpenses &&
                    expensesLoaded &&
                    linked.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'No recorded cost',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ),
                if (!widget.options &&
                    trip.canReadExpenses &&
                    linked.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const Divider(height: 1, color: _border),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Total cost',
                          style: TextStyle(
                            color: _dark,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          totals.entries
                              .map((e) => formatTripMoney(e.value, e.key))
                              .join(' + '),
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            color: _dark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (final expense in linked)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        expense.data()['title'] as String? ?? 'Expense',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        formatTripMoney(
                          tripExpenseAmount(expense.data()),
                          tripExpenseCurrency(expense.data()),
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: trip.canEditExpenses
                          ? IconButton(
                              tooltip: 'Edit expense',
                              icon: const Icon(
                                Icons.edit_outlined,
                                color: _teal,
                              ),
                              onPressed: () => showTripExpenseSheet(
                                context,
                                trip: trip,
                                reservation: booking,
                                expense: expense,
                              ),
                            )
                          : null,
                      onTap: trip.canEditExpenses
                          ? () => showTripExpenseSheet(
                              context,
                              trip: trip,
                              reservation: booking,
                              expense: expense,
                            )
                          : null,
                    ),
                ],
                if (booking.addToItinerary)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Linked to itinerary · Start date',
                      style: TextStyle(
                        color: _teal,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 5,
                  runSpacing: 2,
                  children: [
                    if (booking.url.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _openLink(booking.url),
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        label: Text(
                          widget.options
                              ? 'Open offer / search'
                              : 'Open booking',
                        ),
                      ),
                    if (widget.options && trip.canEdit)
                      FilledButton.icon(
                        onPressed: () => _confirm(trip, booking),
                        icon: const Icon(Icons.check_circle_outline, size: 17),
                        label: const Text('I booked this'),
                      ),
                    if (trip.canEdit)
                      TextButton.icon(
                        onPressed: () => _edit(trip, booking),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Edit'),
                      ),
                    if (trip.canEdit)
                      TextButton.icon(
                        onPressed: () => _delete(trip, booking),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFC62828),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 17),
                        label: const Text('Delete'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _tripStream,
    builder: (context, tripSnapshot) {
      final data = tripSnapshot.data?.data();
      final trip = data == null ? null : Trip.fromMap(widget.trip.id, data);
      return Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background,
          foregroundColor: _dark,
          title: Text(
            widget.options ? 'Saved travel options' : 'Reservations',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        floatingActionButton: trip?.canEdit == true
            ? FloatingActionButton(
                tooltip: widget.options ? 'Save option' : 'Add reservation',
                onPressed: () {
                  if (trip != null) {
                    _edit(trip);
                  }
                },
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                shape: const CircleBorder(),
                child: const Icon(Icons.add_rounded),
              )
            : null,
        body: tripSnapshot.hasError || (tripSnapshot.hasData && trip == null)
            ? const Center(child: Text('Trip unavailable.'))
            : trip == null
            ? const Center(child: CircularProgressIndicator(color: _teal))
            : StreamBuilder<List<TripReservation>>(
                stream: _bookings,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text('Could not load reservations.'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: _teal),
                    );
                  }
                  final bookings = snapshot.data!;
                  Widget list(
                    List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses,
                    bool loaded,
                    bool error,
                  ) => ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
                    children: [
                      Text(
                        trip.displayTitle,
                        style: const TextStyle(
                          color: _dark,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        widget.options
                            ? 'Shortlist flights and stays. These are not confirmed bookings and prices may change.'
                            : 'Keep all your travel confirmations together.',
                        style: const TextStyle(color: _muted),
                      ),
                      const SizedBox(height: 16),
                      if (!widget.options &&
                          bookings.any(
                            (booking) => booking.outsideTripDates(
                              trip.startDate,
                              trip.endDate,
                            ),
                          ))
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Some reservations are outside your current trip dates. '
                            'Their original booking dates have been preserved. '
                            'Review or update them with the provider before editing the saved details.',
                            style: TextStyle(
                              color: Color(0xFF9A5B12),
                              height: 1.4,
                            ),
                          ),
                        ),
                      if (!widget.options &&
                          IntercityLeg.needingReview(
                            IntercityLeg.forSchedule(
                              trip.citySchedule,
                              trip.startDate,
                            ),
                            bookings,
                          ).isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Some intercity reservations no longer match your city schedule. Check their original dates and route below. They have not been changed.',
                            style: TextStyle(
                              color: Color(0xFF9A5B12),
                              height: 1.4,
                            ),
                          ),
                        ),
                      if (!widget.options &&
                          IntercityLeg.forSchedule(
                            trip.citySchedule,
                            trip.startDate,
                          ).isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.only(bottom: 10),
                          child: Text(
                            'Between cities',
                            style: TextStyle(
                              color: _dark,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        for (final leg in IntercityLeg.forSchedule(
                          trip.citySchedule,
                          trip.startDate,
                        ))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: IntercityTransferCard(
                              trip: trip,
                              leg: leg,
                              bookings: bookings,
                              expenses: expenses,
                              expensesLoaded: loaded,
                              showExpenseSummary: false,
                            ),
                          ),
                        const Padding(
                          padding: EdgeInsets.only(top: 6, bottom: 10),
                          child: Text(
                            'All reservations',
                            style: TextStyle(
                              color: _dark,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                      if (error)
                        const Text(
                          'Could not load recorded costs.',
                          style: TextStyle(color: _muted),
                        ),
                      if (bookings.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(25),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.confirmation_number_outlined,
                                color: _teal,
                                size: 44,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                widget.options
                                    ? 'No saved options yet'
                                    : 'No reservations yet',
                                style: const TextStyle(
                                  color: _dark,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.options
                                    ? 'Save a flight or hotel link to compare later.'
                                    : 'Add your flights, stays, transport or tours.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: _muted),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final booking in bookings)
                          _card(
                            trip,
                            booking,
                            expenses: expenses,
                            expensesLoaded: loaded,
                          ),
                    ],
                  );
                  if (widget.options || !trip.canReadExpenses) {
                    return list([], false, false);
                  }
                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _expenses,
                    builder: (context, costs) => list(
                      costs.data?.docs ?? [],
                      costs.hasData,
                      costs.hasError,
                    ),
                  );
                },
              ),
      );
    },
  );
}

/// Shared card used on the city transition day and in Reservations.
class IntercityTransferCard extends StatelessWidget {
  const IntercityTransferCard({
    super.key,
    required this.trip,
    required this.leg,
    required this.bookings,
    this.expenses = const [],
    this.expensesLoaded = false,
    this.showExpenseSummary = true,
  });

  final Trip trip;
  final IntercityLeg leg;
  final List<TripReservation> bookings;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses;
  final bool expensesLoaded;
  final bool showExpenseSummary;

  String _recordedCost(TripReservation booking) {
    final totals = <String, double>{};
    for (final expense in expenses) {
      final data = expense.data();
      if (data['reservationId'] != booking.id &&
          data['activityId'] !=
              TripReservationService.itineraryId(booking.id)) {
        continue;
      }
      final currency = tripExpenseCurrency(data);
      totals.update(
        currency,
        (value) => value + tripExpenseAmount(data),
        ifAbsent: () => tripExpenseAmount(data),
      );
    }
    return totals.isEmpty
        ? 'No cost recorded'
        : totals.entries
              .map((entry) => formatTripMoney(entry.value, entry.key))
              .join(' + ');
  }

  Future<void> _openDirections(BuildContext context, bool driving) async {
    try {
      if (await launchUrl(
        leg.directions(driving: driving),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // A failed external launch is reported below.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open directions.')),
      );
    }
  }

  Future<void> _add(BuildContext context) async {
    if (!trip.canEdit) return;
    final mode = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'How are you traveling?',
                  style: TextStyle(
                    color: _dark,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (final item in [
                ('Train', Icons.train_outlined),
                ('Bus', Icons.directions_bus_outlined),
                ('Flight', Icons.flight_outlined),
                ('Car rental', Icons.directions_car_outlined),
                ('Taxi / Ride-hailing', Icons.local_taxi_outlined),
                ('Other transport', Icons.directions_transit_outlined),
              ])
                ListTile(
                  leading: Icon(item.$2, color: _teal),
                  title: Text(item.$1),
                  onTap: () => Navigator.pop(sheet, item.$1),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || mode == null) return;
    final type = switch (mode) {
      'Flight' => ReservationType.flight,
      'Car rental' => ReservationType.carRental,
      'Taxi / Ride-hailing' => ReservationType.taxi,
      'Other transport' => ReservationType.otherTransport,
      _ => ReservationType.trainBus,
    };
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ReservationEditorScreen(trip: trip, draft: leg.draft(type, mode)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = bookings.where(leg.matches).toList();
    final mismatched = bookings
        .where(
          (booking) =>
              booking.intercity &&
              leg.matchesRoute(booking) &&
              !leg.matches(booking),
        )
        .toList();
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFD7EDF1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.alt_route_rounded,
                  color: _teal,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Intercity transport',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      leg.label,
                      style: const TextStyle(
                        color: _dark,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Day ${leg.arrivalDay} · ${_dateLabel(context, leg.arrivalDate)}',
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<bool>(
                tooltip: 'Directions',
                icon: const Icon(
                  Icons.directions_outlined,
                  color: _teal,
                  size: 21,
                ),
                onSelected: (driving) => _openDirections(context, driving),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: false,
                    child: ListTile(
                      leading: Icon(Icons.directions_transit_outlined),
                      title: Text('Transit'),
                    ),
                  ),
                  PopupMenuItem(
                    value: true,
                    child: ListTile(
                      leading: Icon(Icons.directions_car_outlined),
                      title: Text('Driving'),
                    ),
                  ),
                ],
              ),
              if (trip.canEdit)
                IconButton.filledTonal(
                  tooltip: 'Add transport booking',
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFD7EDF1),
                    foregroundColor: _teal,
                    minimumSize: const Size(36, 36),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.add_rounded, size: 22),
                ),
            ],
          ),
          if (mismatched.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Check saved transport dates in Reservations.',
                style: TextStyle(color: Color(0xFF9A5B12), fontSize: 11),
              ),
            ),
          if (matches.isEmpty)
            const Padding(
              padding: EdgeInsets.only(left: 46, top: 6),
              child: Text(
                'No booking yet',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
            )
          else ...[
            const Divider(color: _border, height: 15),
            for (final booking in matches)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(reservationIcon(booking.type), color: _teal, size: 19),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            booking.title,
                            style: const TextStyle(
                              color: _dark,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            _when(context, booking),
                            style: const TextStyle(color: _muted, fontSize: 11),
                          ),
                          if (booking.provider.isNotEmpty)
                            Text(
                              booking.provider,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11,
                              ),
                            ),
                          if (showExpenseSummary &&
                              trip.canReadExpenses &&
                              expensesLoaded)
                            Text(
                              _recordedCost(booking),
                              style: const TextStyle(
                                color: _dark,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          if (!booking.addToItinerary)
                            const Text(
                              'Not linked to itinerary',
                              style: TextStyle(color: _muted, fontSize: 11),
                            ),
                        ],
                      ),
                    ),
                    if (trip.canEdit)
                      IconButton(
                        tooltip: 'Edit reservation',
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: _teal,
                          size: 19,
                        ),
                        onPressed: () => Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ReservationEditorScreen(
                              trip: trip,
                              booking: booking,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Keeps the reservation list live when a city transition is shown in itinerary.
class ItineraryIntercityTransfer extends StatefulWidget {
  const ItineraryIntercityTransfer({
    super.key,
    required this.trip,
    required this.leg,
    this.expenses = const [],
    this.expensesLoaded = false,
  });

  final Trip trip;
  final IntercityLeg leg;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> expenses;
  final bool expensesLoaded;

  @override
  State<ItineraryIntercityTransfer> createState() =>
      _ItineraryIntercityTransferState();
}

class _ItineraryIntercityTransferState
    extends State<ItineraryIntercityTransfer> {
  late Stream<List<TripReservation>> _bookings;

  @override
  void initState() {
    super.initState();
    _bookings = TripReservationService().watch(widget.trip.id);
  }

  @override
  void didUpdateWidget(covariant ItineraryIntercityTransfer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) {
      _bookings = TripReservationService().watch(widget.trip.id);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<TripReservation>>(
    stream: _bookings,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text(
          'Could not load transport reservations.',
          style: TextStyle(color: _muted),
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      return IntercityTransferCard(
        trip: widget.trip,
        leg: widget.leg,
        bookings: snapshot.data!,
        expenses: widget.expenses,
        expensesLoaded: widget.expensesLoaded,
      );
    },
  );
}

class ReservationEditorScreen extends StatefulWidget {
  const ReservationEditorScreen({
    super.key,
    required this.trip,
    this.booking,
    this.draft,
    this.optionMode = false,
    this.sourceOptionId,
    this.initialType,
  });

  final Trip trip;
  final TripReservation? booking;
  final TripReservation? draft;
  final bool optionMode;
  final String? sourceOptionId;
  final ReservationType? initialType;

  @override
  State<ReservationEditorScreen> createState() =>
      _ReservationEditorScreenState();
}

class _ReservationEditorScreenState extends State<ReservationEditorScreen> {
  final _service = TripReservationService();
  final _form = GlobalKey<FormState>();
  late ReservationType _type;
  late DateTime _date;
  DateTime? _endDate;
  late String _startTime;
  late String _endTime;
  late bool _linked;
  late bool _intercity;
  bool _saving = false;
  bool _confirmed = false;
  bool _importing = false;
  ImportedCostScope _importedCostScope = ImportedCostScope.unspecified;
  String _currency = 'EUR';
  bool _currencyChosen = false;
  final _cost = TextEditingController();
  Stream<QuerySnapshot<Map<String, dynamic>>>? _recordedExpenses;

  bool get _quick =>
      !widget.optionMode && widget.booking == null && !_converting;

  bool get _canRecordCost => _quick && widget.trip.canEditExpenses;

  bool get _converting => widget.sourceOptionId != null;

  final _title = TextEditingController();
  final _provider = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _address = TextEditingController();
  final _url = TextEditingController();
  final _notes = TextEditingController();
  final _flightNumber = TextEditingController();
  String? _selectedAirlineCode;
  final _departureAirport = TextEditingController();
  final _arrivalAirport = TextEditingController();
  bool _airportsInvalid = false;
  final _departureTerminal = TextEditingController();
  final _arrivalTerminal = TextEditingController();

  @override
  void initState() {
    super.initState();
    final booking = widget.booking ?? widget.draft;
    _type = booking?.type ?? widget.initialType ?? ReservationType.flight;
    _date = DateUtils.dateOnly(booking?.date ?? widget.trip.startDate);
    _endDate =
        booking?.endDate ??
        (_quick && _type == ReservationType.accommodation
            ? DateUtils.dateOnly(widget.trip.endDate)
            : null);
    _startTime = booking?.startTime ?? '';
    _endTime = booking?.endTime ?? '';
    _linked = !widget.optionMode && (booking?.addToItinerary ?? _quick);
    _intercity = !widget.optionMode && (booking?.intercity ?? false);
    _title.text = booking?.title ?? '';
    final provider = booking?.provider ?? '';
    _provider.text =
        _converting && (provider == 'Skyscanner' || provider == 'Booking.com')
        ? ''
        : provider;
    _from.text = booking?.from ?? '';
    _to.text = booking?.to ?? '';
    _address.text = booking?.address ?? '';
    // A saved search link is not a booking confirmation link.
    _url.text = _converting ? '' : booking?.url ?? '';
    _notes.text = booking?.notes ?? '';
    _flightNumber.text = booking?.flightNumber ?? '';
    _departureAirport.text = booking?.departureAirport ?? '';
    _arrivalAirport.text = booking?.arrivalAirport ?? '';
    _departureTerminal.text = booking?.departureTerminal ?? '';
    _arrivalTerminal.text = booking?.arrivalTerminal ?? '';
    if (_canRecordCost) {
      _loadCurrency();
    }
    if (!widget.optionMode &&
        widget.booking != null &&
        widget.trip.canReadExpenses) {
      _recordedExpenses = FirebaseFirestore.instance
          .collection('trips')
          .doc(widget.trip.id)
          .collection('expenses')
          .snapshots();
    }
    if (_quick && booking == null && _type == ReservationType.flight) {
      _suggestArrival();
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _provider,
      _from,
      _to,
      _address,
      _url,
      _notes,
      _cost,
      _flightNumber,
      _departureAirport,
      _arrivalAirport,
      _departureTerminal,
      _arrivalTerminal,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _transport => _type.isTransport;

  bool get _withinTrip {
    final first = DateUtils.dateOnly(widget.trip.startDate);
    final last = DateUtils.dateOnly(widget.trip.endDate);
    return !_date.isBefore(first) && !_date.isAfter(last);
  }

  String get _startLabel => switch (_type) {
    ReservationType.flight ||
    ReservationType.trainBus ||
    ReservationType.taxi ||
    ReservationType.otherTransport => 'Departure',
    ReservationType.accommodation => 'Check-in',
    ReservationType.carRental => 'Pick-up',
    _ => 'Start',
  };

  String get _endLabel => switch (_type) {
    ReservationType.flight ||
    ReservationType.trainBus ||
    ReservationType.taxi ||
    ReservationType.otherTransport => 'Arrival',
    ReservationType.accommodation => 'Check-out',
    ReservationType.carRental => 'Drop-off',
    _ => 'End',
  };

  Future<void> _loadCurrency() async {
    try {
      final settings = await TripBudgetSettingsService()
          .document(widget.trip.id)
          .get();
      final currency = settings.data()?['budgetCurrency'];
      if (!mounted ||
          _currencyChosen ||
          currency is! String ||
          !tripCurrencyCodes.contains(currency)) {
        return;
      }
      setState(() => _currency = currency);
    } catch (_) {
      // Default to EUR when no budget settings are accessible.
    }
  }

  Future<void> _suggestArrival() async {
    try {
      final city = widget.trip.city ?? widget.trip.destination.split(',').first;
      final catalog = await AirportCatalog.load();
      final entry = catalog.suggest(city, widget.trip.countryCode);
      if (!mounted ||
          _importing ||
          _type != ReservationType.flight ||
          _arrivalAirport.text.isNotEmpty ||
          entry == null ||
          entry.metropolitan) {
        return;
      }
      final matches = catalog
          .search(city)
          .where(
            (a) =>
                !a.metropolitan &&
                a.city.toLowerCase() == entry.city.toLowerCase() &&
                a.countryCode == entry.countryCode,
          );
      if (matches.length != 1) return;
      setState(() {
        _arrivalAirport.text = entry.code;
        _to.text = entry.location;
      });
    } catch (_) {
      // Manual offline selection is still available.
    }
  }

  String get _bookingTitle {
    if (_quick && _type == ReservationType.flight && !_intercity) {
      return 'Flight ${_departureAirport.text.trim()} → ${_arrivalAirport.text.trim()}';
    }
    return _title.text.trim();
  }

  Future<void> _chooseCurrency() async {
    final selected = await showTripCurrencyPicker(context, _currency);
    if (!mounted || selected == null) return;
    setState(() {
      _currency = selected;
      _currencyChosen = true;
    });
  }

  Future<void> _importBooking() async {
    if (_importing || _saving) return;
    final source = await showDialog<String>(
      context: context,
      builder: (_) => const _ReservationImportDialog(),
    );
    if (!mounted || source == null) return;
    setState(() => _importing = true);
    try {
      final result = await ReservationImportService().extract(source, _type);
      if (!mounted) return;
      setState(() {
        if (result.title.isNotEmpty) _title.text = result.title;
        if (result.provider.isNotEmpty) _provider.text = result.provider;
        if (_type == ReservationType.flight) {
          if (result.flightNumber.isNotEmpty) {
            _flightNumber.text = result.flightNumber;
          }
          if (result.departureAirport.isNotEmpty) {
            if (_departureAirport.text != result.departureAirport) {
              _departureTerminal.clear();
            }
            _departureAirport.text = result.departureAirport;
            if (!_intercity) _from.text = result.departureAirport;
          }
          if (result.arrivalAirport.isNotEmpty) {
            if (_arrivalAirport.text != result.arrivalAirport) {
              _arrivalTerminal.clear();
            }
            _arrivalAirport.text = result.arrivalAirport;
            if (!_intercity) _to.text = result.arrivalAirport;
          }
        }
        if (result.startDate != null) _date = result.startDate!;
        if (result.endDate != null && !result.endDate!.isBefore(_date)) {
          _endDate = result.endDate;
        } else if (_endDate?.isBefore(_date) == true) {
          _endDate = null;
        }
        if (result.startTime.isNotEmpty) _startTime = result.startTime;
        if (result.endTime.isNotEmpty) _endTime = result.endTime;
        if (_canRecordCost &&
            result.amount != null &&
            tripCurrencyCodes.contains(result.currency)) {
          _cost.text = result.amount!.toString();
          _currency = result.currency;
          _currencyChosen = true;
          _importedCostScope = _type == ReservationType.flight
              ? result.costScope
              : ImportedCostScope.unspecified;
        }
        if (!_withinTrip) _linked = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _type == ReservationType.flight && result.amount == null
                ? 'Flight details filled. No unambiguous ticket price was found; enter the cost manually.'
                : 'Check the extracted details before saving. Missing fields use your current values.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not extract the booking. Try again or enter details manually.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _pickDate(bool end) async {
    FocusScope.of(context).unfocus();
    final picked = await showDatePicker(
      context: context,
      initialDate: end ? _endDate ?? _date : _date,
      firstDate: end ? _date : DateTime(1800),
      lastDate: DateTime(2200, 12, 31),
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (end) {
        _endDate = picked;
      } else {
        _date = picked;
        if (_endDate?.isBefore(picked) == true) _endDate = null;
        if (!_withinTrip) _linked = false;
      }
    });
  }

  Future<void> _pickTime(bool end) async {
    FocusScope.of(context).unfocus();
    final current = end ? _endTime : _startTime;
    final parts = current.split(':');
    final initial = current.isNotEmpty && TripReservation.validTime(current)
        ? TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]))
        : const TimeOfDay(hour: 9, minute: 0);
    final picked = await showWaypointTimePicker(
      context: context,
      initialTime: initial,
    );
    if (!mounted || picked == null) return;
    final value =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (end) {
        _endTime = value;
      } else {
        _startTime = value;
      }
    });
  }

  ReservationPlaceKind? get _placeKind => switch (_type) {
    ReservationType.accommodation => ReservationPlaceKind.accommodation,
    ReservationType.restaurant => ReservationPlaceKind.restaurant,
    ReservationType.activity => ReservationPlaceKind.activity,
    ReservationType.trainBus => ReservationPlaceKind.transportStop,
    ReservationType.carRental => ReservationPlaceKind.carRental,
    ReservationType.taxi => ReservationPlaceKind.taxi,
    ReservationType.otherTransport => ReservationPlaceKind.transportStop,
    _ => null,
  };

  Widget _placeNameField(ReservationPlaceKind kind, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: ReservationPlaceAutocompleteField(
      key: ValueKey('reservation-place-${_type.name}'),
      controller: _title,
      trip: widget.trip,
      date: _date,
      kind: kind,
      label: label,
      enabled: !_saving && !_importing,
      onQueryChanged: (_) => _address.clear(),
      onSelected: (place) => setState(() {
        _title.text = place.name;
        _address.text = place.address;
      }),
    ),
  );

  Future<void> _pickAirport(bool arrival) async {
    FocusScope.of(context).unfocus();
    final controller = arrival ? _arrivalAirport : _departureAirport;
    final selected = await showAirportPicker(
      context,
      title: arrival ? 'Arrival airport' : 'Departure airport',
      selectedCode: controller.text,
      airportsOnly: true,
    );
    if (!mounted || selected == null) return;
    setState(() {
      _airportsInvalid = false;
      if (controller.text != selected.code) {
        (arrival ? _arrivalTerminal : _departureTerminal).clear();
      }
      controller.text = selected.code;
      // Preserve separately entered intercity city names.
      final route = arrival ? _to : _from;
      if (!_intercity &&
          (selected.location.isNotEmpty || route.text.trim().isEmpty)) {
        route.text = selected.location.isEmpty
            ? selected.code
            : selected.location;
      }
    });
  }

  Future<void> _save() async {
    if (_saving ||
        _importing ||
        (_converting && !_confirmed) ||
        !_form.currentState!.validate()) {
      return;
    }
    if (_quick &&
        _type == ReservationType.flight &&
        !_intercity &&
        (_departureAirport.text.isEmpty ||
            _arrivalAirport.text.isEmpty ||
            _departureAirport.text == _arrivalAirport.text)) {
      setState(() => _airportsInvalid = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose different departure and arrival airports.'),
        ),
      );
      return;
    }
    final costText = _cost.text.trim();
    final cost = costText.isEmpty
        ? null
        : double.tryParse(costText.replaceAll(',', '.'));
    if (_canRecordCost &&
        costText.isNotEmpty &&
        (cost == null || !cost.isFinite || cost <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid positive cost.')),
      );
      return;
    }
    final booking = TripReservation(
      id: widget.booking?.id ?? '',
      type: _type,
      title: _bookingTitle,
      date: _date,
      endDate: _endDate,
      startTime: _startTime,
      endTime: _endTime,
      provider: _provider.text.trim(),
      reference: widget.optionMode ? '' : widget.booking?.reference ?? '',
      from: _transport ? _from.text.trim() : '',
      to: _transport ? _to.text.trim() : '',
      address: _address.text.trim(),
      url: _url.text.trim(),
      notes: _notes.text.trim(),
      addToItinerary: !widget.optionMode && _linked && _withinTrip,
      intercity: !widget.optionMode && _transport && _intercity,
      flightNumber: _type == ReservationType.flight
          ? (_selectedAirlineCode == null
                ? _flightNumber.text.trim()
                : AirlineCatalog.numberFor(
                    AirlineEntry(_selectedAirlineCode!, _provider.text),
                    _flightNumber.text,
                  ))
          : '',
      departureAirport: _type == ReservationType.flight
          ? _departureAirport.text.trim()
          : '',
      arrivalAirport: _type == ReservationType.flight
          ? _arrivalAirport.text.trim()
          : '',
      departureTerminal: _type == ReservationType.flight
          ? _departureTerminal.text.trim()
          : '',
      arrivalTerminal: _type == ReservationType.flight
          ? _arrivalTerminal.text.trim()
          : '',
      // Retain older stay details without exposing them in the simplified form.
      roomType: _type == ReservationType.accommodation
          ? (widget.booking ?? widget.draft)?.roomType ?? ''
          : '',
      guestDetails: _type == ReservationType.accommodation
          ? (widget.booking ?? widget.draft)?.guestDetails ?? ''
          : '',
    );
    final error = booking.validate();
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      if (widget.optionMode) {
        await _service.saveOption(widget.trip.id, booking);
      } else {
        await _service.save(
          widget.trip.id,
          booking,
          sourceOptionId: widget.sourceOptionId,
          initialCost: _canRecordCost ? cost : null,
          currency: _currency,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.optionMode
                  ? 'Could not save option. Check trip access and try again.'
                  : 'Could not save reservation. Check trip access and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(String label, {String? hint}) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: false,
    fillColor: const Color(0xFFF7FAFB),
    border: UnderlineInputBorder(borderSide: const BorderSide(color: _border)),
    enabledBorder: UnderlineInputBorder(
      borderSide: const BorderSide(color: _border),
    ),
    focusedBorder: UnderlineInputBorder(
      borderSide: const BorderSide(color: _teal, width: 1.5),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool isRequired = false,
    int max = 300,
    int lines = 1,
    bool url = false,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: TextFormField(
      controller: controller,
      enabled: !_saving && !_importing,
      maxLines: lines,
      onChanged: onChanged,
      keyboardType: url ? TextInputType.url : TextInputType.text,
      textCapitalization: url
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      decoration: _decoration(isRequired ? '$label *' : label, hint: hint),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (isRequired && text.isEmpty) return 'Required';
        if (text.length > max) return 'Enter at most $max characters';
        if (url && !TripReservation.validUrl(text)) {
          return 'Enter a valid web link';
        }
        return null;
      },
    ),
  );

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 9),
          child: Text(
            title,
            style: const TextStyle(
              color: _dark,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    ),
  );

  Widget _pickerField(
    String label,
    String value,
    String hint,
    IconData icon,
    VoidCallback onTap, {
    VoidCallback? clear,
    bool compact = false,
    String? error,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: _saving || _importing ? null : onTap,
      child: InputDecorator(
        decoration: _decoration(label).copyWith(
          errorText: error,
          prefixIcon: compact ? null : Icon(icon, color: _teal, size: 18),
          prefixIconConstraints: const BoxConstraints(minWidth: 32),
          suffixIconConstraints: const BoxConstraints(minWidth: 32),
          contentPadding: const EdgeInsets.fromLTRB(0, 14, 0, 5),
          suffixIcon: clear == null
              ? const Icon(Icons.expand_more_rounded, color: _teal)
              : IconButton(
                  tooltip: 'Clear $label',
                  onPressed: _saving || _importing ? null : clear,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: _muted,
                  ),
                ),
        ),
        child: Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: value.isEmpty ? _muted : _dark,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );

  void _clearAirport(bool arrival) {
    setState(() {
      _airportsInvalid = false;
      final airport = arrival ? _arrivalAirport : _departureAirport;
      final terminal = arrival ? _arrivalTerminal : _departureTerminal;
      airport.clear();
      terminal.clear();
      if (!_intercity) {
        (arrival ? _to : _from).clear();
      }
    });
  }

  Future<void> _pickTerminal(bool arrival) async {
    FocusScope.of(context).unfocus();
    final controller = arrival ? _arrivalTerminal : _departureTerminal;
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _ReservationTerminalPicker(
        label: arrival ? 'Arrival terminal' : 'Departure terminal',
        initial: controller.text,
      ),
    );
    if (!mounted || selected == null) return;
    setState(() => controller.text = selected);
  }

  Widget _flightAirport(bool arrival) {
    final airport = arrival ? _arrivalAirport : _departureAirport;
    final city = (arrival ? _to : _from).text.trim();
    final value = airport.text.isEmpty
        ? ''
        : [
            airport.text,
            if (city.isNotEmpty && city.toUpperCase() != airport.text) city,
          ].join(' · ');
    return _pickerField(
      arrival ? 'To *' : 'From *',
      value,
      'Airport',
      arrival ? Icons.flight_land_outlined : Icons.flight_takeoff_outlined,
      () => _pickAirport(arrival),
      compact: true,
      error:
          _airportsInvalid &&
              (value.isEmpty || _departureAirport.text == _arrivalAirport.text)
          ? 'Choose different airports'
          : null,
      clear: airport.text.isEmpty ? null : () => _clearAirport(arrival),
    );
  }

  Widget _flightRoute() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _flightAirport(false)),
      const SizedBox(width: 8),
      Expanded(child: _flightAirport(true)),
    ],
  );

  Widget _extraDetails() => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(top: 8),
    shape: const Border(),
    collapsedShape: const Border(),
    maintainState: true,
    title: const Text(
      'Add more details',
      style: TextStyle(color: _teal, fontWeight: FontWeight.w700),
    ),
    subtitle: _provider.text.trim().isEmpty
        ? null
        : Text(
            _provider.text.trim(),
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
    children: [
      if (_type != ReservationType.flight) _field(_provider, 'Provider'),
      if (_type == ReservationType.flight) ...[
        _pickerField(
          'Departure terminal',
          _departureTerminal.text,
          'Select terminal',
          Icons.door_front_door_outlined,
          () => _pickTerminal(false),
          clear: _departureTerminal.text.isEmpty
              ? null
              : () => setState(_departureTerminal.clear),
        ),
        _pickerField(
          'Arrival terminal',
          _arrivalTerminal.text,
          'Select terminal',
          Icons.door_front_door_outlined,
          () => _pickTerminal(true),
          clear: _arrivalTerminal.text.isEmpty
              ? null
              : () => setState(_arrivalTerminal.clear),
        ),
      ],
      _field(_notes, 'Notes', max: 2000, lines: 2),
    ],
  );

  Widget _costField() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: TextFormField(
          controller: _cost,
          enabled: !_saving && !_importing,
          onChanged: (_) {
            if (_importedCostScope != ImportedCostScope.unspecified) {
              setState(
                () => _importedCostScope = ImportedCostScope.unspecified,
              );
            }
          },
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: _decoration('Total cost (optional)', hint: '0.00'),
          validator: (value) {
            final text = (value ?? '').trim();
            if (text.isEmpty) return null;
            final amount = double.tryParse(text.replaceAll(',', '.'));
            return amount == null || !amount.isFinite || amount <= 0
                ? 'Enter a valid positive amount'
                : null;
          },
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 100,
        child: TripCurrencyField(
          currency: _currency,
          onTap: _saving || _importing ? null : _chooseCurrency,
        ),
      ),
    ],
  );

  Widget _editExpenses() {
    final booking = widget.booking!;
    return _section('Expenses', [
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _recordedExpenses,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'Could not load recorded costs.',
              style: TextStyle(color: _muted),
            );
          }
          if (!snapshot.hasData) {
            return const LinearProgressIndicator(color: _teal);
          }
          final linked = snapshot.data!.docs
              .where(
                (expense) => isReservationExpense(expense.data(), booking.id),
              )
              .toList();
          final totals = reservationExpenseTotals(
            linked.map((expense) => expense.data()),
            booking.id,
          );
          final total = totals.entries
              .map((e) => formatTripMoney(e.value, e.key))
              .join(' + ');
          final canEdit =
              widget.trip.canEditExpenses && !_saving && !_importing;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Total cost',
                      style: TextStyle(
                        color: _dark,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      total.isEmpty ? 'No cost recorded' : total,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        color: _teal,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
              if (linked.isNotEmpty) const Divider(color: _border, height: 22),
              for (final expense in linked)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    expense.data()['title'] as String? ?? 'Expense',
                    style: const TextStyle(
                      color: _dark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    formatTripMoney(
                      tripExpenseAmount(expense.data()),
                      tripExpenseCurrency(expense.data()),
                    ),
                  ),
                  trailing: canEdit
                      ? const Icon(Icons.edit_outlined, color: _teal)
                      : null,
                  onTap: canEdit
                      ? () => showTripExpenseSheet(
                          context,
                          trip: widget.trip,
                          reservation: booking,
                          expense: expense,
                        )
                      : null,
                ),
              if (widget.trip.canEditExpenses) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: !canEdit
                      ? null
                      : () async {
                          FocusScope.of(context).unfocus();
                          await showTripExpenseSheet(
                            context,
                            trip: widget.trip,
                            reservation: booking,
                            additionalReservationExpense: true,
                            preferredCurrency: totals.length == 1
                                ? totals.keys.first
                                : null,
                          );
                        },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add expense'),
                ),
                const Text(
                  'Extra luggage, room upgrades and other costs are saved directly to Budget. The total updates here automatically.',
                  style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                ),
              ],
            ],
          );
        },
      ),
    ]);
  }

  Widget _scheduleRow(bool end) {
    final date = end ? _endDate : _date;
    final time = end ? _endTime : _startTime;
    return LayoutBuilder(
      builder: (context, constraints) {
        final dateField = _pickerField(
          'Date',
          date == null
              ? ''
              : MaterialLocalizations.of(context).formatShortDate(date),
          'Choose date',
          Icons.calendar_today_outlined,
          () => _pickDate(end),
          compact: true,
          clear: end && date != null
              ? () => setState(() => _endDate = null)
              : null,
        );
        final timeField = _pickerField(
          'Time',
          time,
          'Select time',
          Icons.schedule_outlined,
          () => _pickTime(end),
          compact: true,
          clear: time.isEmpty
              ? null
              : () => setState(() {
                  if (end) {
                    _endTime = '';
                  } else {
                    _startTime = '';
                  }
                }),
        );
        if (constraints.maxWidth < 240) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [dateField, timeField],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: dateField),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: timeField),
          ],
        );
      },
    );
  }

  Widget _scheduleCard(bool end) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Text(
          end ? _endLabel : _startLabel,
          style: const TextStyle(
            color: _teal,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      _scheduleRow(end),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      backgroundColor: _background,
      foregroundColor: _dark,
      title: Text(
        widget.optionMode
            ? (widget.booking == null
                  ? 'Save travel option'
                  : 'Edit travel option')
            : _converting
            ? 'Confirm reservation'
            : widget.booking == null
            ? 'Add ${_type.label.toLowerCase()}'
            : 'Edit reservation',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: SafeArea(
      top: false,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (widget.optionMode)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Save a public offer or search link for later. This does not make a booking.',
                  style: TextStyle(color: _muted, height: 1.4),
                ),
              ),
            if (_converting)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Review the actual booking confirmation. Correct dates, times and provider details before saving. A round trip may need two flight reservations.',
                  style: TextStyle(color: _muted, height: 1.4),
                ),
              ),
            if (_quick &&
                !_intercity &&
                AiTripPlannerService.isConfigured &&
                (_type == ReservationType.flight ||
                    _type == ReservationType.accommodation))
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: TextButton.icon(
                    onPressed: _saving || _importing ? null : _importBooking,
                    style: TextButton.styleFrom(
                      foregroundColor: _teal,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: _importing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: _teal,
                            ),
                          )
                        : const Icon(Icons.auto_awesome, size: 16),
                    label: Text(
                      _importing ? 'Reading booking…' : 'Auto-fill with AI',
                    ),
                  ),
                ),
              ),
            _section(
              _type == ReservationType.flight ? 'Flight details' : _type.label,
              [
                if (!_quick) ...[
                  DropdownButtonFormField<ReservationType>(
                    initialValue: _type,
                    isExpanded: true,
                    decoration: _decoration('Booking type'),
                    items: [
                      for (final type in ReservationType.values)
                        if (!widget.optionMode ||
                            type == ReservationType.flight ||
                            type == ReservationType.accommodation)
                          DropdownMenuItem(
                            value: type,
                            child: Text(type.label),
                          ),
                    ],
                    onChanged: _saving || _importing
                        ? null
                        : (value) {
                            if (value != null) setState(() => _type = value);
                          },
                  ),
                  const SizedBox(height: 12),
                ],
                if (_placeKind != null)
                  _placeNameField(
                    _placeKind!,
                    _type == ReservationType.accommodation
                        ? 'Hotel or accommodation name'
                        : _type == ReservationType.restaurant
                        ? 'Restaurant or cafe name'
                        : _type == ReservationType.activity
                        ? 'Activity or attraction name'
                        : _type == ReservationType.carRental
                        ? 'Car rental office'
                        : _type == ReservationType.taxi
                        ? 'Taxi company'
                        : 'Station or transport place',
                  )
                else if (!_quick ||
                    _type != ReservationType.flight ||
                    _intercity)
                  _field(_title, 'Name', isRequired: true, max: 160),
                if (_placeKind != null) ...[
                  _field(
                    _address,
                    'Address (optional)',
                    max: 300,
                    hint: 'Filled from suggestions or enter manually',
                  ),
                ],
                if (_type == ReservationType.flight) ...[
                  _flightRoute(),
                  AirlineAutocompleteField(
                    controller: _provider,
                    enabled: !_saving && !_importing,
                    onEdited: () => _selectedAirlineCode = null,
                    onSelected: (airline) => setState(() {
                      _selectedAirlineCode = airline.code;
                      _flightNumber.text = AirlineCatalog.numberFor(
                        airline,
                        _flightNumber.text,
                      );
                    }),
                  ),
                  _field(
                    _flightNumber,
                    'Flight number (optional)',
                    hint: _selectedAirlineCode == null
                        ? 'e.g. W6 1234'
                        : 'e.g. ${_selectedAirlineCode!} 1234',
                    max: 40,
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Airline list is offline. Enter the departure and arrival times from your ticket; no live flight lookup is performed.',
                      style: TextStyle(color: _muted, fontSize: 11),
                    ),
                  ),
                ],
                _scheduleCard(false),
                const SizedBox(height: 6),
                _scheduleCard(true),
                if (_canRecordCost) ...[
                  const SizedBox(height: 10),
                  _costField(),
                  if (_type == ReservationType.flight &&
                      _importedCostScope == ImportedCostScope.bookingTotal)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 5, 0, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 17,
                            color: Color(0xFF9A5B12),
                          ),
                          const SizedBox(width: 7),
                          const Expanded(
                            child: Text(
                              'This is the total ticket price, which may include a return flight. '
                              'Record it only once, not again for the return leg.',
                              style: TextStyle(
                                color: Color(0xFF9A5B12),
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 5),
                  const Text(
                    'Added to Budget as paid by you, without splitting. Edit the split in Budget.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                _extraDetails(),
              ],
            ),
            if (_transport &&
                !widget.optionMode &&
                (widget.trip.destinations.length > 1 || _intercity))
              _section('Between cities', [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Intercity transport'),
                  subtitle: const Text(
                    'Match this reservation to your city schedule.',
                  ),
                  value: _intercity,
                  onChanged: _saving || _importing
                      ? null
                      : (value) => setState(() => _intercity = value),
                ),
                if (_intercity) ...[
                  _field(
                    _from,
                    'Departure city',
                    isRequired: true,
                    hint: 'e.g. Rome, Italy',
                  ),
                  _field(
                    _to,
                    'Arrival city',
                    isRequired: true,
                    hint: 'e.g. Florence, Italy',
                  ),
                ],
              ]),
            if (_transport && _type != ReservationType.flight && !_intercity)
              _section('Route', [
                _field(_from, 'From (optional)', hint: 'Station or pick-up'),
                _field(_to, 'To (optional)', hint: 'Station or drop-off'),
              ]),
            if (widget.optionMode)
              _section('Offer link', [
                _field(
                  _url,
                  'Public offer / search link (optional)',
                  url: true,
                  max: 2048,
                ),
              ]),
            if (!widget.optionMode)
              _section('Itinerary', [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Add to itinerary',
                    style: TextStyle(color: _dark, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _withinTrip
                        ? 'Show this booking on its start day. Changing or removing the booking also updates its linked entry.'
                        : 'The start date must be within your trip dates.',
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  value: _linked && _withinTrip,
                  onChanged: _saving || _importing || !_withinTrip
                      ? null
                      : (value) => setState(() => _linked = value),
                ),
                if (widget.booking?.addToItinerary == true && !_linked)
                  const Text(
                    'Saving removes the linked itinerary entry. Recorded expenses stay in Budget.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
              ]),
            if (_recordedExpenses != null) _editExpenses(),
            if (_converting)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _confirmed,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _confirmed = value ?? false),
                  title: const Text(
                    'I have booked this with the provider.',
                    style: TextStyle(color: _dark, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Waypoint does not verify or complete the booking.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ),
              ),
            FilledButton(
              key: const Key('save-reservation'),
              onPressed: _saving || _importing || (_converting && !_confirmed)
                  ? null
                  : _save,
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      widget.optionMode
                          ? (widget.booking == null
                                ? 'Save option'
                                : 'Save changes')
                          : _converting
                          ? 'Confirm reservation'
                          : widget.booking == null
                          ? 'Save ${_type.label.toLowerCase()}'
                          : 'Save changes',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Terminal suggestions are generic, not an airport-specific live terminal list.
class _ReservationTerminalPicker extends StatefulWidget {
  const _ReservationTerminalPicker({
    required this.label,
    required this.initial,
  });

  final String label;
  final String initial;

  @override
  State<_ReservationTerminalPicker> createState() =>
      _ReservationTerminalPickerState();
}

class _ReservationTerminalPickerState
    extends State<_ReservationTerminalPicker> {
  late final TextEditingController _custom = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.label,
            style: const TextStyle(
              color: _dark,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Choose or enter the terminal from your ticket.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final terminal in [
                '1',
                '2',
                '3',
                '4',
                '5',
                'A',
                'B',
                'C',
                'D',
              ])
                ChoiceChip(
                  label: Text('Terminal $terminal'),
                  selected: _custom.text == terminal,
                  onSelected: (_) => Navigator.pop(context, terminal),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _custom,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'Other terminal',
              border: UnderlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () => Navigator.pop(context, _custom.text.trim()),
            child: const Text('Done'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Not set'),
          ),
        ],
      ),
    ),
  );
}

class _ReservationImportDialog extends StatefulWidget {
  const _ReservationImportDialog();

  @override
  State<_ReservationImportDialog> createState() =>
      _ReservationImportDialogState();
}

class _ReservationImportDialogState extends State<_ReservationImportDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WaypointActionDialog(
    title: 'Import booking with AI',
    icon: Icons.auto_awesome_outlined,
    description:
        'Paste only travel details from your confirmation. '
        'Remove names, booking codes, email addresses, passport and '
        'payment details first. The text is sent to AI for extraction.',
    primaryLabel: 'Extract details',
    onConfirm: _text.text.trim().length < 10
        ? null
        : () => Navigator.pop(context, _text.text.trim()),
    children: [
      TextField(
        controller: _text,
        minLines: 3,
        maxLines: 6,
        maxLength: 4000,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Booking details *',
          border: UnderlineInputBorder(),
        ),
      ),
    ],
  );
}
