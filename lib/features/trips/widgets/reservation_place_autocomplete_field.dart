import 'dart:async';
import 'package:flutter/material.dart';

import '../models/trip.dart';
import '../services/reservation_place_lookup.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);
const _muted = Color(0xFF527487);
const _border = Color(0xFFE0EBEF);

/// Inline search: typing stays available even without network results.
class ReservationPlaceAutocompleteField extends StatefulWidget {
  const ReservationPlaceAutocompleteField({
    super.key,
    required this.controller,
    required this.trip,
    required this.date,
    required this.kind,
    required this.onSelected,
    this.onQueryChanged,
    this.enabled = true,
    this.maxLength = 160,
    this.label = 'Place name',
  });

  final TextEditingController controller;
  final Trip trip;
  final DateTime date;
  final ReservationPlaceKind kind;
  final ValueChanged<ReservationPlaceMatch> onSelected;
  final ValueChanged<String>? onQueryChanged;
  final bool enabled;
  final int maxLength;
  final String label;

  @override
  State<ReservationPlaceAutocompleteField> createState() =>
      _ReservationPlaceAutocompleteFieldState();
}

class _ReservationPlaceAutocompleteFieldState extends State<ReservationPlaceAutocompleteField> {
  final _focus = FocusNode();
  final _lookup = ReservationPlaceLookup();
  Timer? _debounce;
  int _generation = 0;
  bool _loading = false;
  bool _selected = false;
  bool _show = false;
  String? _error;
  List<ReservationPlaceMatch> _matches = [];

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant ReservationPlaceAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        oldWidget.trip.id != widget.trip.id ||
        !DateUtils.isSameDay(oldWidget.date, widget.date)) {
      _cancel();
      _matches = [];
      _error = null;
      if (_focus.hasFocus && widget.controller.text.trim().length >= 3) {
        _schedule(widget.controller.text);
      }
    }
  }

  @override
  void dispose() {
    _cancel();
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _cancel() {
    _debounce?.cancel();
    _generation++;
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) {
      _cancel();
      if (mounted) setState(() => _show = false);
    } else {
      _selected = false;
      setState(() => _show = true);
      if (widget.controller.text.trim().length >= 3) {
        _schedule(widget.controller.text);
      }
    }
  }

  void _changed(String query) {
    _selected = false;
    widget.onQueryChanged?.call(query);
    _schedule(query);
  }

  void _schedule(String query) {
    _cancel();
    final term = query.trim();
    if (term.length < 3) {
      setState(() { _matches = []; _error = null; _loading = false; });
      return;
    }
    setState(() { _matches = []; _error = null; _loading = true; _show = true; });
    // Debounce to protect Geoapify's free quota while users type.
    _debounce = Timer(const Duration(milliseconds: 650), () => _search(term));
  }

  Future<void> _search(String term) async {
    if (!_focus.hasFocus || !widget.enabled || _selected) return;
    final token = ++_generation;
    final scope = ReservationPlaceSearchScope.fromTrip(widget.trip, widget.date);
    if (!scope.hasCoordinates) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'No coordinates for this destination. Enter manually.';
        });
      }
      return;
    }
    setState(() => _loading = true);
    try {
      final matches = await _lookup.search(scope: scope, kind: widget.kind, query: term);
      if (!mounted || token != _generation || !_focus.hasFocus) return;
      setState(() { _loading = false; _matches = matches; });
    } catch (_) {
      if (!mounted || token != _generation || !_focus.hasFocus) return;
      setState(() {
        _loading = false;
        _matches = [];
        _error = 'Suggestions unavailable. You can still enter the name manually.';
      });
    }
  }

  void _choose(ReservationPlaceMatch match) {
    _cancel();
    _selected = true;
    widget.controller.text = match.name;
    widget.onSelected(match);
    _focus.unfocus();
    setState(() { _show = false; _matches = []; _error = null; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final scope = ReservationPlaceSearchScope.fromTrip(widget.trip, widget.date);
    final visible = _show && widget.enabled && !_selected && widget.controller.text.trim().length >= 3;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(
        controller: widget.controller,
        focusNode: _focus,
        enabled: widget.enabled,
        maxLines: 1,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.search,
        onChanged: _changed,
        onFieldSubmitted: (_) => _focus.unfocus(),
        decoration: InputDecoration(
          labelText: '${widget.label} *',
          hintText: 'Start typing to see real ${widget.kind.label}',
          suffixIcon: _loading
            ? const Padding(padding: EdgeInsets.all(15), child: SizedBox(
                width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: _teal)))
            : const Icon(Icons.search_rounded, color: _teal),
          filled: true, fillColor: const Color(0xFFF7FAFB),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: _border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: _border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: _teal, width: 1.5)),
        ),
        validator: (value) {
          final name = value?.trim() ?? '';
          if (name.isEmpty) return 'Required';
          if (name.length > widget.maxLength) return 'Enter at most ${widget.maxLength} characters';
          return null;
        },
      ),
      if (visible && (_matches.isNotEmpty || _error != null || (!_loading && scope.hasCoordinates))) ...[
        const SizedBox(height: 5),
        Container(
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(12), border: Border.all(color: _border),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12, offset: const Offset(0, 4))]),
          child: _error != null || _matches.isEmpty
            ? Padding(padding: const EdgeInsets.all(12),
                child: Text(_error ?? 'No suggestions found. Continue typing or enter the place manually.',
                  style: const TextStyle(color: _muted, fontSize: 12)))
            : ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: _matches.length > 6 ? 6 : _matches.length,
                itemBuilder: (context, index) {
                  final match = _matches[index];
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.place_outlined, color: _teal),
                    title: Text(match.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _dark, fontWeight: FontWeight.w600)),
                    subtitle: match.address.isEmpty ? null : Text(match.address,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 11)),
                    onTap: () => _choose(match),
                  );
                }),
        ),
      ],
      if (visible && !_loading && _matches.isEmpty && _error == null &&
          !scope.hasCoordinates)
        const Padding(padding: EdgeInsets.only(top: 5),
          child: Text('No destination location available. Enter the name manually.',
            style: TextStyle(color: _muted, fontSize: 12))),
    ]);
  }
}
