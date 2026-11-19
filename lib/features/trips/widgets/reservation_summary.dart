import 'package:flutter/material.dart';

import '../models/trip_reservation.dart';

const _dark = Color(0xFF16425B);
const _teal = Color(0xFF087E8B);
const _muted = Color(0xFF527487);

/// Displays recorded information only. Flight times are local, so no
/// duration is calculated from two potentially different time zones.
class ReservationSummary extends StatelessWidget {
  const ReservationSummary({super.key, required this.booking});
  final TripReservation booking;

  Widget _endpoint(String value, String time, String label) => Expanded(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
      const SizedBox(height: 2),
      Text(value.isEmpty ? '—' : value,
        maxLines: 2, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _dark, fontWeight: FontWeight.w700, fontSize: 13)),
      if (time.isNotEmpty)
        Text(time, style: const TextStyle(color: _dark,
          fontSize: 12, fontWeight: FontWeight.w600)),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final flight = booking.type == ReservationType.flight;
    final nights = booking.nights;
    final localizations = MaterialLocalizations.of(context);
    final from = flight
        ? (booking.departureAirport.isNotEmpty ? booking.departureAirport : booking.from)
        : localizations.formatShortDate(booking.date);
    final to = flight
        ? (booking.arrivalAirport.isNotEmpty ? booking.arrivalAirport : booking.to)
        : booking.endDate == null ? '' : localizations.formatShortDate(booking.endDate!);
    final detail = flight
        ? [booking.provider, booking.flightNumber].where((v) => v.isNotEmpty).join(' · ')
        : (nights == null ? '' : '$nights ${nights == 1 ? 'night' : 'nights'}');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (detail.isNotEmpty) ...[
        Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _teal, fontSize: 11,
            fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
      ],
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _endpoint(from, booking.startTime, flight ? 'Departure' : 'Check-in'),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 5, vertical: 8),
          child: Icon(Icons.arrow_forward_rounded, color: _muted, size: 16)),
        _endpoint(to, booking.endTime, flight ? 'Arrival' : 'Check-out'),
      ]),
    ]);
  }
}
