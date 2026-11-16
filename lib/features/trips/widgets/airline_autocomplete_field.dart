import 'package:flutter/material.dart';

import '../services/airline_catalog.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);
const _muted = Color(0xFF527487);
const _border = Color(0xFFE0EBEF);

/// Fast local suggestions without an airline or flight-data API.
class AirlineAutocompleteField extends StatefulWidget {
  const AirlineAutocompleteField({
    super.key,
    required this.controller,
    required this.onSelected,
    this.onEdited,
    this.enabled = true,
  });

  final TextEditingController controller;
  final ValueChanged<AirlineEntry> onSelected;
  final VoidCallback? onEdited;
  final bool enabled;

  @override
  State<AirlineAutocompleteField> createState() => _AirlineAutocompleteFieldState();
}

class _AirlineAutocompleteFieldState extends State<AirlineAutocompleteField> {
  final _focus = FocusNode();
  bool _show = false;
  bool _selected = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_focus.hasFocus) _selected = false;
    setState(() => _show = _focus.hasFocus);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _choose(AirlineEntry entry) {
    _selected = true;
    widget.controller.text = entry.name;
    widget.onSelected(entry);
    _focus.unfocus();
    setState(() => _show = false);
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.controller.text.trim();
    final airlines = query.isNotEmpty ? AirlineCatalog.search(query).take(6).toList()
      : AirlineCatalog.entries.take(6).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(
          controller: widget.controller, focusNode: _focus, enabled: widget.enabled,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            widget.onEdited?.call();
            setState(() => _selected = false);
          },
          decoration: InputDecoration(
            labelText: 'Airline (optional)',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            suffixIcon: const Icon(Icons.flight_outlined, color: _teal),
            filled: true, fillColor: const Color(0xFFF7FAFB),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _border)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _teal, width: 1.5)),
          ),
          validator: (value) => (value?.trim().length ?? 0) > 300
            ? 'Enter at most 300 characters' : null,
        ),
        if (_show && !_selected && widget.enabled && airlines.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 5),
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(color: Colors.white,
              borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
            child: ListView.builder(
              shrinkWrap: true, padding: EdgeInsets.zero,
              itemCount: airlines.length,
              itemBuilder: (context, index) {
                final entry = airlines[index];
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.flight, color: _teal),
                  title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dark)),
                  subtitle: Text(entry.code, style: const TextStyle(color: _muted, fontSize: 12)),
                  onTap: () => _choose(entry),
                );
              },
            ),
          ),
      ]),
    );
  }
}
