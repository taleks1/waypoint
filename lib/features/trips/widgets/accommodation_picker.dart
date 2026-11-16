import 'dart:async';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/accommodation_lookup.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);
const _muted = Color(0xFF527487);

Future<AccommodationMatch?> showAccommodationPicker(BuildContext context, {
  required Trip trip, required DateTime checkIn, String initialQuery = '',
}) => showModalBottomSheet<AccommodationMatch>(
  context: context, isScrollControlled: true, useSafeArea: true,
  backgroundColor: Colors.white, showDragHandle: true,
  builder: (_) => _AccommodationPicker(trip: trip, checkIn: checkIn, initialQuery: initialQuery),
);

class _AccommodationPicker extends StatefulWidget {
  const _AccommodationPicker({required this.trip, required this.checkIn, required this.initialQuery});
  final Trip trip;
  final DateTime checkIn;
  final String initialQuery;

  @override
  State<_AccommodationPicker> createState() => _AccommodationPickerState();
}

class _AccommodationPickerState extends State<_AccommodationPicker> {
  late final TextEditingController _query;
  late final AccommodationSearchScope _scope;
  final _lookup = AccommodationLookup();
  Timer? _debounce;
  int _request = 0;
  List<AccommodationMatch> _matches = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery);
    _scope = AccommodationSearchScope.fromTrip(widget.trip, widget.checkIn);
    if (_query.text.trim().length >= 3) {
      _debounce = Timer(const Duration(milliseconds: 250), _search);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _request++;
    _query.dispose();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _request++;
    if (value.trim().length < 3) {
      setState(() { _matches = []; _error = null; _loading = false; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 500), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final query = _query.text.trim();
    final request = ++_request;
    if (query.length < 3) return;
    if (!_scope.hasCoordinates) {
      setState(() { _loading = false; _matches = []; _error =
        'This destination has no coordinates. Enter the hotel manually.'; });
      return;
    }
    setState(() { _loading = true; _error = null; _matches = []; });
    try {
      final result = await _lookup.search(scope: _scope, query: query);
      if (!mounted || request != _request) return;
      setState(() { _loading = false; _matches = result; });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() { _loading = false; _matches = [];
        _error = 'Could not search hotels. Check your connection and Geoapify key.'; });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SizedBox(
      height: (MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom) * 0.76,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.fromLTRB(18, 4, 18, 3), child:
          Text('Find your accommodation', style: TextStyle(color: _dark,
            fontSize: 20, fontWeight: FontWeight.w800))),
        Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Text('Search in ${_scope.city}. Results are real mapped places, not available rooms.',
            style: const TextStyle(color: _muted, fontSize: 12))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _query, autofocus: true, textInputAction: TextInputAction.search,
            onChanged: _changed, onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'Hotel, guesthouse, apartment…',
              prefixIcon: const Icon(Icons.search, color: _teal),
              suffixIcon: IconButton(tooltip: 'Search', icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: _search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          )),
        const SizedBox(height: 10),
        if (_loading) const LinearProgressIndicator(color: _teal, minHeight: 2),
        Expanded(child: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(25),
              child: Text(_error!, textAlign: TextAlign.center,
                style: const TextStyle(color: _muted))))
          : _matches.isEmpty
          ? Center(child: Text(_query.text.trim().length < 3
              ? 'Enter at least 3 letters of the hotel name.'
              : _loading ? 'Searching nearby accommodations…'
              : 'No matching accommodations found. You can enter a hotel manually.',
              textAlign: TextAlign.center, style: const TextStyle(color: _muted)))
          : ListView.separated(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: _matches.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final match = _matches[index];
              return ListTile(
                leading: const Icon(Icons.hotel_outlined, color: _teal),
                title: Text(match.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: match.address.isNotEmpty
                  ? Text(match.address, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12))
                  : null,
                onTap: () => Navigator.pop(context, match),
              );
            },
          )),
        const Padding(padding: EdgeInsets.fromLTRB(18, 6, 18, 12),
          child: Text('Place information: Geoapify / OpenStreetMap. Verify your booking details with the hotel.',
            style: TextStyle(color: _muted, fontSize: 11))),
      ]),
    ),
  );
}
