import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/trip.dart';
import '../models/trip_reservation.dart';
import '../services/travel_search_links.dart';
import '../services/airport_catalog.dart';
import '../services/destination_search_service.dart';
import '../widgets/airport_picker.dart';
import '../widgets/destination_search_field.dart';
import 'trip_reservations_screen.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);
const _muted = Color(0xFF527487);
const _background = Color(0xFFF0F7FA);
const _border = Color(0xFFE0EBEF);

/// Search real offers on the provider's website, without a paid API.
class TripTravelSearchScreen extends StatefulWidget {
  const TripTravelSearchScreen({super.key, required this.trip, required this.flights});

  final Trip trip;
  final bool flights;

  @override
  State<TripTravelSearchScreen> createState() => _TripTravelSearchScreenState();
}

class _TripTravelSearchScreenState extends State<TripTravelSearchScreen> {
  final _form = GlobalKey<FormState>();
  final _origin = TextEditingController();
  final _destination = TextEditingController();
  final _hotelCity = TextEditingController();
  late DateTime _start;
  late DateTime _end;
  late int _adults;
  int _rooms = 1;
  bool _roundTrip = true;
  bool _direct = false;
  String _cabin = 'economy';
  bool _opening = false;
  AirportEntry? _originAirport;
  AirportEntry? _destinationAirport;
  Destination? _selectedHotelCity;

  bool get _flights => widget.flights;
  bool get _hasEnd => !_flights || _roundTrip;
  String get _provider => _flights ? 'Skyscanner' : 'Booking.com';

  static const _cabins = <String, String>{
    'economy': 'Economy',
    'premiumeconomy': 'Premium economy',
    'business': 'Business',
    'first': 'First class',
  };

  @override
  void initState() {
    super.initState();
    final trip = widget.trip;
    final primary = trip.city?.trim() ?? '';
    final city = primary.isEmpty ? trip.destination.split(',').first.trim() : primary;
    _destination.text = TravelSearchLinks.suggestedCode(city, trip.countryCode);
    _hotelCity.text = trip.destination.trim();
    _start = DateUtils.dateOnly(trip.startDate);
    _end = DateUtils.dateOnly(trip.endDate);
    if (!_flights && !_end.isAfter(_start)) {
      _end = _nextDay(_start);
    }
    _adults = trip.effectiveTravelers.clamp(1, _flights ? 9 : 30).toInt();
    if (_flights) {
      _resolveAirport(city, trip.countryCode);
    }
  }

  Future<void> _resolveAirport(String city, String? country) async {
    try {
      final catalog = await AirportCatalog.load();
      if (!mounted || _destinationAirport != null) return;
      final existing = catalog.byCode(_destination.text);
      final suggested = existing ?? catalog.suggest(city, country);
      if (suggested != null) {
        setState(() {
          _destinationAirport = suggested;
          _destination.text = suggested.code;
        });
      }
    } catch (_) {
      // The picker can retry the asset load; existing known codes still work.
    }
  }

  Future<void> _chooseAirport(TextEditingController controller, String title) async {
    FocusScope.of(context).unfocus();
    final selected = await showAirportPicker(context, title: title, selectedCode: controller.text);
    if (!mounted || selected == null) return;
    setState(() {
      controller.text = selected.code;
      if (controller == _origin) {
        _originAirport = selected;
      } else {
        _destinationAirport = selected;
      }
    });
  }

  @override
  void dispose() {
    _origin.dispose();
    _destination.dispose();
    _hotelCity.dispose();
    super.dispose();
  }

  DateTime _nextDay(DateTime day) => DateTime(day.year, day.month, day.day + 1);

  String _dateLabel(DateTime date) =>
      MaterialLocalizations.of(context).formatMediumDate(date);

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickDate(bool end) async {
    FocusScope.of(context).unfocus();
    final today = DateUtils.dateOnly(DateTime.now());
    final earliest = end
        ? (_flights ? _start : _nextDay(_start))
        : today;
    final first = earliest.isBefore(today) ? today : earliest;
    final last = DateTime(today.year + 3, 12, 31);
    if (first.isAfter(last)) {
      _message('Choose a departure or check-in date within the next three years.');
      return;
    }
    final current = end ? _end : _start;
    final initial = current.isBefore(first) ? first : current.isAfter(last) ? last : current;
    final selected = await showDatePicker(
      context: context, initialDate: initial, firstDate: first, lastDate: last,
    );
    if (!mounted || selected == null) return;
    setState(() {
      if (end) {
        _end = selected;
      } else {
        _start = selected;
        if (_end.isBefore(_start) || (!_flights && !_end.isAfter(_start))) {
          _end = _flights ? _start : _nextDay(_start);
        }
      }
    });
  }

  Uri? _validatedLink() {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return null;
    final today = DateUtils.dateOnly(DateTime.now());
    if (_start.isBefore(today)) {
      _message('Choose a departure or check-in date today or later.');
      return null;
    }
    try {
      if (_flights) {
        return TravelSearchLinks.flights(
          origin: _origin.text,
          destination: _destination.text,
          departure: _start,
          returnDate: _roundTrip ? _end : null,
          adults: _adults, cabin: _cabin, direct: _direct,
        );
      }
      return TravelSearchLinks.hotels(
        destination: _hotelCity.text, checkIn: _start, checkOut: _end,
        adults: _adults, rooms: _rooms,
      );
    } on ArgumentError {
      _message('Check your dates, destination and traveler details.');
      return null;
    }
  }

  Future<void> _openProvider(Uri uri) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _message('Could not open $_provider. Try again or open the provider website.');
      }
    } catch (_) {
      if (mounted) {
        _message('Could not open $_provider.');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _search() async {
    final link = _validatedLink();
    if (link != null) await _openProvider(link);
  }

  TripReservation _draft(Uri link) {
    final from = _origin.text.trim().toUpperCase();
    final to = _destination.text.trim().toUpperCase();
    final city = _hotelCity.text.trim();
    final details = _flights
        ? '$_adults adult(s) · ${_cabins[_cabin]}'
          '${_roundTrip ? ' · Return search: ${TripReservation.dayKey(_end)}' : ' · One way'}'
          '${_direct ? ' · Direct flights only' : ''}'
        : '$_adults adult(s) · $_rooms room(s)';
    return TripReservation(
      id: '', type: _flights ? ReservationType.flight : ReservationType.accommodation,
      title: _flights ? 'Flight $from → $to' : 'Stay in $city',
      date: _start,
      // A round-trip return search date is not the arrival date of a flight.
      endDate: _flights ? null : _end,
      provider: _provider,
      from: _flights ? from : '',
      to: _flights ? to : '',
      address: _flights ? '' : city,
      url: link.toString(),
      notes: 'Search preferences: $details',
    );
  }

  Future<void> _saveOption() async {
    if (!widget.trip.canEdit) return;
    final link = _validatedLink();
    if (link == null) return;
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => ReservationEditorScreen(
        trip: widget.trip, optionMode: true, draft: _draft(link),
      ),
    ));
    if (mounted && saved == true) {
      _message('Saved to travel options. Not a confirmed booking.');
    }
  }

  void _viewOptions() {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => TripReservationsScreen(trip: widget.trip, options: true),
    ));
  }

  InputDecoration _decoration(String label, {String? hint, IconData? icon}) =>
      InputDecoration(
        labelText: label, hintText: hint,
        prefixIcon: icon == null ? null : Icon(icon, color: _teal),
        filled: true, fillColor: const Color(0xFFF7FAFB),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: _teal, width: 1.5)),
      );

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 9),
        child: Text(title, style: const TextStyle(color: _dark, fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    ]),
  );

  Widget _airportField(TextEditingController controller, String label, IconData icon) {
    final selected = controller == _origin ? _originAirport : _destinationAirport;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(
        controller: controller,
        readOnly: true,
        onTap: () => _chooseAirport(controller, label),
        decoration: _decoration(label, hint: 'Choose an airport or city', icon: icon).copyWith(
          suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded, color: _teal),
        ),
        validator: (value) {
          if (!TravelSearchLinks.validAirportCode(value ?? '')) {
            return 'Choose an airport or city.';
          }
          if (controller == _destination && _origin.text.trim().toUpperCase() == value!.trim().toUpperCase()) {
            return 'Choose a different destination.';
          }
          return null;
        },
      ),
      if (selected != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(5, 5, 5, 8),
          child: Text('${selected.name}${selected.location.isEmpty ? '' : ' · ${selected.location}'}',
            style: const TextStyle(color: _muted, fontSize: 12)),
        ),
    ]);
  }

  Widget _dateRow(String title, DateTime date, bool end) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.calendar_month_outlined, color: _teal),
    title: Text(title, style: const TextStyle(color: _muted, fontSize: 12)),
    subtitle: Text(_dateLabel(date), style: const TextStyle(color: _dark, fontWeight: FontWeight.w700, fontSize: 15)),
    trailing: const Icon(Icons.chevron_right_rounded, color: _teal),
    onTap: () => _pickDate(end),
  );

  Widget _counter(String label, String subtitle, int value, int max, ValueChanged<int> onChange) => Row(
    children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: _dark, fontWeight: FontWeight.w700)),
        Text(subtitle, style: const TextStyle(color: _muted, fontSize: 12)),
      ])),
      IconButton(tooltip: 'Fewer $label', onPressed: value > 1 ? () => onChange(value - 1) : null,
        icon: const Icon(Icons.remove_circle_outline, color: _teal)),
      Text('$value', style: const TextStyle(color: _dark, fontWeight: FontWeight.w800)),
      IconButton(tooltip: 'More $label', onPressed: value < max ? () => onChange(value + 1) : null,
        icon: const Icon(Icons.add_circle_outline, color: _teal)),
    ],
  );

  Widget _flightFields() => _section('Route', [
    Wrap(spacing: 8, children: [
      ChoiceChip(label: const Text('Round trip'), selected: _roundTrip, onSelected: (_) => setState(() => _roundTrip = true)),
      ChoiceChip(label: const Text('One way'), selected: !_roundTrip, onSelected: (_) => setState(() => _roundTrip = false)),
    ]),
    const SizedBox(height: 12),
    _airportField(_origin, 'From', Icons.flight_takeoff_rounded),
    const SizedBox(height: 8),
    _airportField(_destination, 'To', Icons.flight_land_rounded),
    Text('Trip destination: ${widget.trip.destination}. Choose any airport or metropolitan city from the worldwide list.',
      style: const TextStyle(color: _muted, fontSize: 12, height: 1.4)),
  ]);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      backgroundColor: _background, foregroundColor: _dark,
      title: Text(_flights ? 'Find flights' : 'Find accommodation', style: const TextStyle(fontWeight: FontWeight.w800)),
    ),
    body: SafeArea(
      top: false,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(color: const Color(0xFFD7EDF1), borderRadius: BorderRadius.circular(18)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(_flights ? Icons.flight_outlined : Icons.hotel_outlined, color: _teal, size: 30),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.trip.displayTitle, style: const TextStyle(color: _dark, fontWeight: FontWeight.w800, fontSize: 18)),
                  const SizedBox(height: 5),
                  Text('Search real offers on $_provider. Dates and travelers are prefilled from your trip. Confirm availability and prices with the provider.',
                    style: const TextStyle(color: _muted, fontSize: 13, height: 1.45)),
                ])),
              ]),
            ),
            if (_flights) _flightFields()
            else _section('Destination', [
              DestinationSearchField(
                controller: _hotelCity,
                decoration: _decoration('City or destination', icon: Icons.location_on_outlined),
                onDestinationSelected: (value) => _selectedHotelCity = value,
                onDestinationCleared: () => _selectedHotelCity = null,
                validator: (value) {
                  final city = value?.trim() ?? '';
                  if (city.isEmpty) return 'Enter a destination.';
                  if (city.length > 140) return 'Use a shorter city or destination name.';
                  if (city != widget.trip.destination.trim() && _selectedHotelCity == null) {
                    return 'Choose a city from the search results.';
                  }
                  return null;
                },
              ),
            ]),
            _section('Dates', [
              _dateRow(_flights ? 'Departure' : 'Check-in', _start, false),
              if (_hasEnd) ...[
                const Divider(color: _border),
                _dateRow(_flights ? 'Return' : 'Check-out', _end, true),
              ],
            ]),
            _section(_flights ? 'Passengers & preferences' : 'Guests & rooms', [
              _counter('Adults', 'Adjust the trip traveler count for this search', _adults, _flights ? 9 : 30, (value) => setState(() {
                _adults = value;
                if (_rooms > value) _rooms = value;
              })),
              if (!_flights) ...[
                const Divider(color: _border),
                _counter('Rooms', 'At least one adult per room', _rooms, _adults.clamp(1, 10).toInt(), (value) => setState(() => _rooms = value)),
              ] else ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _cabin,
                  isExpanded: true,
                  decoration: _decoration('Cabin class'),
                  items: [for (final entry in _cabins.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value))],
                  onChanged: (value) {
                    if (value != null) setState(() => _cabin = value);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Direct flights only', style: TextStyle(color: _dark, fontSize: 14)),
                  value: _direct, onChanged: (value) => setState(() => _direct = value),
                ),
              ],
              const Text('Adult-only search. For children, infants or other special requests, adjust the passenger details on the provider website.',
                style: TextStyle(color: _muted, fontSize: 12, height: 1.4)),
            ]),
            FilledButton.icon(
              onPressed: _opening ? null : _search,
              style: FilledButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
              icon: _opening ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search_rounded),
              label: Text('Search on $_provider', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 10),
            if (widget.trip.canEdit)
              OutlinedButton.icon(
                onPressed: _saveOption,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Save search / offer'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: _teal),
              ),
            TextButton.icon(
              onPressed: _viewOptions,
              icon: const Icon(Icons.bookmarks_outlined),
              label: const Text('Saved travel options'),
              style: TextButton.styleFrom(foregroundColor: _teal),
            ),
            TextButton(
              onPressed: _opening ? null : () => _openProvider(Uri.https(_flights ? 'www.skyscanner.net' : 'www.booking.com', _flights ? '/flights' : '/')),
              child: Text('Open $_provider website instead'),
            ),
            const SizedBox(height: 8),
            const Text('Waypoint does not sell tickets or reserve rooms. A saved search or offer is not a confirmed reservation. Book on the provider website, then use “I booked this” to record the actual confirmation.',
              textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12, height: 1.5)),
          ],
        ),
      ),
    ),
  );
}
