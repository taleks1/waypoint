import 'package:flutter/material.dart';

import '../models/ai_trip_preferences.dart';
import '../services/ai_trip_planner_service.dart';
import '../services/destination_search_service.dart';
import 'create_trip_screen.dart';
import 'trip_creation_choice_screen.dart';

class AiTripPlannerScreen extends StatefulWidget {
  const AiTripPlannerScreen({super.key, this.interpret});
  final Future<AiTripPreferences> Function(String)? interpret;

  @override
  State<AiTripPlannerScreen> createState() => _AiTripPlannerScreenState();
}

class _AiTripPlannerScreenState extends State<AiTripPlannerScreen> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _background = Color(0xFFF0F7FA);
  static const _examples = [
    'A romantic weekend in Paris for two.',
    '5 days in Rome with a €600 budget, museums and Italian food.',
    'A relaxing summer trip to Barcelona with friends.',
  ];

  final _prompt = TextEditingController();
  final _destinationService = DestinationSearchService();
  bool _loading = false;
  String? _error;
  AiTripPreferences? _preferences;
  List<Destination> _matches = [];
  Destination? _destination;
  bool _keepBudget = true;

  bool get _configured => widget.interpret != null || AiTripPlannerService.isConfigured;

  @override
  void dispose() {
    _prompt.dispose();
    _destinationService.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final prompt = _prompt.text.trim();
    if (_loading || !_configured || prompt.length < 10) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _preferences = null;
      _matches = [];
      _destination = null;
      _keepBudget = true;
    });
    try {
      final preferences = await (widget.interpret ?? AiTripPlannerService().interpret)(prompt);
      if (!mounted) return;
      var matches = <Destination>[];
      final query = preferences.destination;
      if (query != null) {
        try {
          matches = await _destinationService.search(query);
        } catch (_) {
          // The normal wizard lets the user search for the destination again.
        }
      }
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _matches = matches;
        _destination = matches.length == 1 ? matches.first : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error is StateError
          ? error.message : 'Could not prepare your trip. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _date(DateTime date) => MaterialLocalizations.of(context).formatMediumDate(date);

  void _continue() {
    final preferences = _preferences;
    if (preferences == null) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => CreateTripScreen(
      aiPreferences: _keepBudget ? preferences : preferences.withoutBudget(),
      initialDestination: _destination,
    )));
  }

  Widget _review(AiTripPreferences preferences) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Review your trip details',
        style: TextStyle(color: _dark, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      Text(preferences.destination ?? 'Destination: choose in the next step'),
      if (_matches.isNotEmpty)
        ..._matches.take(8).map((item) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(item.displayName),
          subtitle: item.admin1 == null ? null : Text(item.admin1!),
          leading: Icon(item == _destination ? Icons.radio_button_checked
              : Icons.radio_button_unchecked, color: _teal),
          selected: item == _destination,
          onTap: () => setState(() => _destination = item),
        ))
      else if (preferences.destination != null)
        const Text('Confirm the real destination in the next step.', style: TextStyle(color: _muted)),
      const Divider(),
      Text(preferences.startDate != null && preferences.endDate != null
          ? 'Dates: ${_date(preferences.startDate!)} – ${_date(preferences.endDate!)}'
          : 'Dates: select exact dates in the next step'),
      if (preferences.durationDays != null) Text('Requested duration: ${preferences.durationDays} days'),
      Text('Travelers: ${preferences.travelers?.toString() ?? 'choose in the next step'}'),
      Text('Interests: ${preferences.interests.isEmpty ? 'not specified' : preferences.interests.join(', ')}'),
      Text('Travel style: ${preferences.travelStyle} (saved preference)'),
      if (preferences.budget != null && preferences.currency != null)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero, value: _keepBudget,
          title: Text('Set trip budget: ${preferences.budget} ${preferences.currency}'),
          onChanged: (value) => setState(() => _keepBudget = value ?? false),
        )
      else if (preferences.budget != null)
        Text('Requested budget: ${preferences.budget} — select currency in Budget after saving.'),
      const SizedBox(height: 12),
      const Text('You can edit the details, dates and places in the next steps. No trip is saved yet.',
        style: TextStyle(color: _muted, height: 1.4)),
      const SizedBox(height: 14),
      SizedBox(width: double.infinity, child: FilledButton(
        onPressed: _continue,
        child: const Text('Review & continue'),
      )),
    ]),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      backgroundColor: _background, foregroundColor: _dark,
      leading: IconButton(
        tooltip: 'Back to planning options',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: _loading ? null : () => Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => const TripCreationChoiceScreen())),
      ),
      title: const Text('Plan with AI', style: TextStyle(fontWeight: FontWeight.w800)),
    ),
    body: SafeArea(child: ListView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 32),
      children: [
        Center(child: Container(width: 72, height: 72,
          decoration: const BoxDecoration(color: Color(0xFFD7EDF1), shape: BoxShape.circle),
          child: const Icon(Icons.auto_awesome_rounded, color: _teal, size: 37))),
        const SizedBox(height: 16),
        const Text('Where to next?', textAlign: TextAlign.center,
          style: TextStyle(color: _dark, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text('Describe your destination, dates, budget and interests. We will prepare a trip you can review.',
          textAlign: TextAlign.center, style: TextStyle(color: _muted, height: 1.5)),
        const SizedBox(height: 8),
        const Text('Your prompt is sent to Google Gemini. Do not include private documents or payment details.',
          textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12)),
        const SizedBox(height: 24),
        TextField(
          controller: _prompt, enabled: !_loading, minLines: 5, maxLines: 8, maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() { _preferences = null; _error = null; }),
          decoration: InputDecoration(
            hintText: 'I want to visit Rome for 5 days with my friends...',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 8),
        const Text('Try an example', style: TextStyle(color: _dark, fontWeight: FontWeight.w800)),
        const SizedBox(height: 9),
        for (final example in _examples)
          Padding(padding: const EdgeInsets.only(bottom: 9), child: Material(
            color: Colors.white, borderRadius: BorderRadius.circular(15),
            child: ListTile(
              leading: const Icon(Icons.auto_awesome_outlined, color: _teal),
              title: Text(example, style: const TextStyle(color: _dark, fontSize: 14)),
              trailing: const Icon(Icons.north_east_rounded, color: _muted, size: 17),
              onTap: _loading ? null : () => setState(() {
                _prompt.text = example; _preferences = null; _error = null;
              }),
            ),
          )),
        const SizedBox(height: 12),
        if (!_configured)
          const Padding(padding: EdgeInsets.only(bottom: 12),
            child: Text('AI planning is currently available on Android and iOS. You can still plan your trip manually.',
              style: TextStyle(color: _muted))),
        if (_error != null)
          Padding(padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _configured && !_loading && _prompt.text.trim().length >= 10 ? _generate : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: _teal),
          icon: _loading ? const SizedBox(width: 20, height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.auto_awesome_rounded),
          label: Text(_loading ? 'Preparing your trip...' : 'Generate my trip'),
        )),
        const SizedBox(height: 14),
        if (_preferences != null) _review(_preferences!),
        TextButton(onPressed: _loading ? null : () => Navigator.pushReplacement(context,
          MaterialPageRoute(builder: (_) => const CreateTripScreen())),
          child: const Text('Plan manually instead')),
      ],
    )),
  );
}
