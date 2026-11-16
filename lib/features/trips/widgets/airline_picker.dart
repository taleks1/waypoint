import 'package:flutter/material.dart';
import '../services/airline_catalog.dart';

const _teal = Color(0xFF087E8B);
const _muted = Color(0xFF527487);

Future<AirlineEntry?> showAirlinePicker(BuildContext context, {String initialQuery = ''}) =>
    showModalBottomSheet<AirlineEntry>(
      context: context, useSafeArea: true, isScrollControlled: true,
      showDragHandle: true, backgroundColor: Colors.white,
      builder: (_) => _AirlinePicker(initialQuery: initialQuery),
    );

class _AirlinePicker extends StatefulWidget {
  const _AirlinePicker({required this.initialQuery});
  final String initialQuery;
  @override
  State<_AirlinePicker> createState() => _AirlinePickerState();
}

class _AirlinePickerState extends State<_AirlinePicker> {
  late final TextEditingController _search;
  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.initialQuery);
  }
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = AirlineCatalog.search(_search.text);
    final input = _search.text.trim();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(height: (MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom) * 0.76,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Padding(padding: EdgeInsets.fromLTRB(18, 4, 18, 12),
            child: Text('Choose airline', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              controller: _search, autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, color: _teal),
                labelText: 'Search airline name or code',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
              ),
            )),
          const Padding(padding: EdgeInsets.fromLTRB(18, 7, 18, 7),
            child: Text('Offline airline list. Flight dates and times are not checked.',
              style: TextStyle(color: _muted, fontSize: 11))),
          Expanded(child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: matches.length + (input.isNotEmpty ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == matches.length) {
                return ListTile(
                  leading: const Icon(Icons.edit_outlined, color: _teal),
                  title: Text('Use "$input"'),
                  subtitle: const Text('Airline not listed? Enter its name manually.'),
                  onTap: () => Navigator.pop(context, AirlineEntry('', input)),
                );
              }
              final airline = matches[index];
              return ListTile(
                leading: const Icon(Icons.flight_outlined, color: _teal),
                title: Text(airline.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('IATA code: ${airline.code}', style: const TextStyle(color: _muted)),
                onTap: () => Navigator.pop(context, airline),
              );
            },
          )),
        ]),
      ),
    );
  }
}
