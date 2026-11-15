import 'package:flutter/material.dart';

import '../services/airport_catalog.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);
const _muted = Color(0xFF527487);
const _canvas = Color(0xFFF0F7FA);

Future<AirportEntry?> showAirportPicker(BuildContext context, {
  required String title,
  String? selectedCode,
  bool airportsOnly = false,
}) => Navigator.push<AirportEntry>(context, MaterialPageRoute(
  builder: (_) => AirportPickerScreen(title: title, selectedCode: selectedCode, airportsOnly: airportsOnly),
));

class AirportPickerScreen extends StatefulWidget {
  const AirportPickerScreen({super.key, required this.title, this.selectedCode, this.airportsOnly = false});
  final String title;
  final String? selectedCode;
  final bool airportsOnly;

  @override
  State<AirportPickerScreen> createState() => _AirportPickerScreenState();
}

class _AirportPickerScreenState extends State<AirportPickerScreen> {
  final _search = TextEditingController();
  late Future<AirportCatalog> _catalog;
  bool _citiesOnly = false;

  @override
  void initState() {
    super.initState();
    _catalog = AirportCatalog.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _canvas,
    appBar: AppBar(backgroundColor: _canvas, foregroundColor: _dark,
      title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
      actions: [
        IconButton(
          tooltip: 'Airport data source',
          icon: const Icon(Icons.info_outline),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              scrollable: true,
              title: const Text('Airport catalogue'),
              content: const Text('Airport data adapted from Alexander Bilz (lxndrblz/Airports), licensed under Creative Commons Attribution-ShareAlike 4.0.\n\nhttps://github.com/lxndrblz/Airports\n\nhttps://creativecommons.org/licenses/by-sa/4.0/\n\nAirports and metropolitan codes are searchable offline. Actual routes and availability depend on the booking provider.'),
              actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
            ),
          ),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: TextField(
            key: const Key('airport-search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Airport, city, country or IATA code',
              prefixIcon: const Icon(Icons.search, color: _teal),
              suffixIcon: _search.text.isEmpty ? null : IconButton(
                tooltip: 'Clear search', icon: const Icon(Icons.close),
                onPressed: () => setState(_search.clear),
              ),
              filled: true, fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (!widget.airportsOnly) Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('All airports & cities'), selected: !_citiesOnly,
              onSelected: (_) => setState(() => _citiesOnly = false)),
            ChoiceChip(label: const Text('All-airports city codes'), selected: _citiesOnly,
              onSelected: (_) => setState(() => _citiesOnly = true)),
          ]),
        ),
        Expanded(child: FutureBuilder<AirportCatalog>(
          future: _catalog,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Could not load airport catalogue.'),
                TextButton(onPressed: () => setState(() => _catalog = AirportCatalog.load()), child: const Text('Retry')),
              ]));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator(color: _teal));
            }
            final catalog = snapshot.data!;
            final results = catalog.search(_search.text, citiesOnly: _citiesOnly)
                .where((entry) => !widget.airportsOnly || !entry.metropolitan).toList();
            final code = _search.text.trim().toUpperCase();
            final manual = RegExp(r'^[A-Z]{3}$').hasMatch(code) && catalog.byCode(code) == null;
            if (results.isEmpty && !manual) {
              return const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No matching airports. Try a city name, country or IATA code.', textAlign: TextAlign.center),
              ));
            }
            return ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
              itemCount: results.length + (manual ? 1 : 0),
              itemBuilder: (context, index) {
                if (manual && index == 0) {
                  return ListTile(
                    title: Text('Use code $code'),
                    subtitle: const Text('Not in the catalogue. The provider must validate it.'),
                    leading: const Icon(Icons.flight_outlined, color: _teal),
                    onTap: () => Navigator.pop(context, AirportEntry.manual(code)),
                  );
                }
                final entry = results[index - (manual ? 1 : 0)];
                return Card(
                  color: Colors.white, elevation: 0,
                  margin: const EdgeInsets.only(bottom: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    leading: Icon(entry.metropolitan ? Icons.location_city_outlined : Icons.flight_outlined, color: _teal),
                    title: Text(entry.name, style: const TextStyle(color: _dark, fontWeight: FontWeight.w700, fontSize: 14)),
                    subtitle: Text(entry.metropolitan ? '${entry.location} · All airports' : entry.location,
                      style: const TextStyle(color: _muted, fontSize: 12)),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(entry.code, style: const TextStyle(color: _teal, fontWeight: FontWeight.w800)),
                      if (entry.code == widget.selectedCode) const Icon(Icons.check_circle, size: 15, color: _teal),
                    ]),
                    onTap: () => Navigator.pop(context, entry),
                  ),
                );
              },
            );
          },
        )),
      ]),
    ),
  );
}
