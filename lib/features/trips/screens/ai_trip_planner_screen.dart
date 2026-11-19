import 'package:flutter/material.dart';

import '../models/ai_trip_preferences.dart';
import '../models/trip_pace.dart';
import '../widgets/trip_currency_picker.dart';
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
  static const _background = Color(0xFFF8FAFB);
  static const _examples = [
    'A romantic weekend in Paris for two.',
    '5 days in Rome with a €600 budget, museums and Italian food.',
    'A relaxing summer trip to Barcelona with friends.',
    '9 days in Rome, Florence and Venice, with Italian food and history.',
  ];

  final _prompt = TextEditingController();
  final _destinationService = DestinationSearchService();
  bool _loading = false;
  String? _error;

  bool get _configured =>
      widget.interpret != null || AiTripPlannerService.isConfigured;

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
    });
    try {
      final preferences =
          await (widget.interpret ?? AiTripPlannerService().interpret)(prompt);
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
      final resolved = <Destination>[];
      if (preferences.requestedDestinations.length > 1) {
        for (final query in preferences.requestedDestinations) {
          try {
            final results = await _destinationService.search(query);
            final city = query.split(',').first.trim().toLowerCase();
            final exact = results
                .where((item) => item.city.trim().toLowerCase() == city)
                .toList();
            if (exact.length == 1) resolved.add(exact.single);
          } catch (_) {
            // Unresolved names remain visible in the destination step.
          }
        }
      }
      if (!mounted) return;
      await _review(preferences, matches, resolved);
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is StateError
            ? error.message
            : 'Could not prepare your trip. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _date(DateTime date) =>
      MaterialLocalizations.of(context).formatMediumDate(date);

  Future<void> _review(
    AiTripPreferences preferences,
    List<Destination> matches,
    List<Destination> resolved,
  ) async {
    final requestedCity = preferences.destination
        ?.split(',')
        .first
        .trim()
        .toLowerCase();
    final exact = matches
        .where((item) => item.city.trim().toLowerCase() == requestedCity)
        .toList();
    final choices = exact.isNotEmpty ? exact : matches;
    Destination? selected = exact.length == 1 ? exact.first : null;
    var keepBudget = true;
    var budgetCurrency = preferences.currency;

    final result =
        await showDialog<
          ({Destination? destination, bool keepBudget, String? currency})
        >(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              scrollable: true,
              title: const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: _teal),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Review your trip details',
                      style: TextStyle(
                        color: _dark,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Check the details from your prompt. We will only ask for missing information.',
                    style: TextStyle(color: _muted, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  if (preferences.requestedDestinations.length > 1)
                    _detail(
                      Icons.location_on_outlined,
                      'Destinations',
                      preferences.requestedDestinations.join(' → '),
                    )
                  else
                    _detail(
                      Icons.location_on_outlined,
                      'Destination',
                      selected?.displayName ??
                          preferences.destination ??
                          'Choose in the next step',
                    ),
                  if (preferences.requestedDestinations.length <= 1 &&
                      selected == null &&
                      choices.isNotEmpty)
                    ...choices
                        .take(8)
                        .map(
                          (item) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(item.displayName),
                            subtitle: item.admin1 == null
                                ? null
                                : Text(item.admin1!),
                            leading: const Icon(
                              Icons.radio_button_unchecked,
                              color: _teal,
                            ),
                            onTap: () => setDialogState(() => selected = item),
                          ),
                        ),
                  if (preferences.requestedDestinations.length <= 1 &&
                      selected != null &&
                      choices.length > 1)
                    TextButton(
                      onPressed: () => setDialogState(() => selected = null),
                      child: const Text('Choose a different match'),
                    ),
                  if (selected == null && preferences.destination != null)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Confirm a city here or search in the next step.',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                  _detail(
                    Icons.calendar_today_outlined,
                    'Dates',
                    preferences.startDate != null && preferences.endDate != null
                        ? '${_date(preferences.startDate!)} – ${_date(preferences.endDate!)}'
                        : 'Choose in the next step',
                  ),
                  if (preferences.durationDays != null)
                    _detail(
                      Icons.timelapse_rounded,
                      'Duration',
                      '${preferences.durationDays} days',
                    ),
                  _detail(
                    Icons.people_outline,
                    'Travelers',
                    preferences.travelers?.toString() ??
                        'Choose in the next step',
                  ),
                  _detail(
                    Icons.favorite_border,
                    'Interests',
                    preferences.interests.isEmpty
                        ? 'Choose in the next step'
                        : preferences.interests.join(', '),
                  ),
                  _detail(
                    Icons.explore_outlined,
                    'Travel style',
                    preferences.travelStyle == null
                        ? 'Choose in the next step'
                        : TripPace.fromName(preferences.travelStyle).label,
                  ),
                  if (preferences.budget != null) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: keepBudget,
                      title: Text(
                        'Save trip budget: ${preferences.budget} ${budgetCurrency ?? ''}',
                      ),
                      onChanged: (value) =>
                          setDialogState(() => keepBudget = value ?? false),
                    ),
                    if (keepBudget)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.currency_exchange),
                        label: Text(
                          budgetCurrency == null
                              ? 'Choose currency'
                              : 'Currency: $budgetCurrency',
                        ),
                        onPressed: () async {
                          final currency = await showTripCurrencyPicker(
                            context,
                            budgetCurrency ?? 'EUR',
                          );
                          if (currency != null && context.mounted) {
                            setDialogState(() => budgetCurrency = currency);
                          }
                        },
                      ),
                    if (keepBudget && budgetCurrency == null)
                      const Text(
                        'Choose a currency to save your budget.',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                  ],
                  const SizedBox(height: 6),
                  const Text(
                    'No trip is saved yet. Edit your prompt if any confirmed detail is incorrect.',
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Edit prompt'),
                ),
                FilledButton(
                  onPressed:
                      keepBudget &&
                          preferences.budget != null &&
                          budgetCurrency == null
                      ? null
                      : () => Navigator.pop(dialogContext, (
                          destination: selected,
                          keepBudget: keepBudget,
                          currency: budgetCurrency,
                        )),
                  child: const Text('Review & continue'),
                ),
              ],
            ),
          ),
        );
    if (!mounted || result == null) return;
    final currency = result.currency;
    final confirmed = !result.keepBudget
        ? preferences.withoutBudget()
        : currency != null
        ? preferences.withBudgetCurrency(currency)
        : preferences;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CreateTripScreen(
          aiPreferences: confirmed,
          initialDestination: preferences.requestedDestinations.length > 1
              ? null
              : result.destination,
          initialDestinations: resolved,
        ),
      ),
    );
  }

  Widget _detail(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _teal, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: _dark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      backgroundColor: _background,
      foregroundColor: _dark,
      leading: IconButton(
        tooltip: 'Back to planning options',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: _loading
            ? null
            : () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => const TripCreationChoiceScreen(),
                ),
              ),
      ),
      title: const Text(
        'Plan with AI',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 32),
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: Color(0xFFD7EDF1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: _teal,
                size: 37,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Where to next?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _dark,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Describe your destination, dates, budget and interests. We will prepare a trip you can review.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.5),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your prompt is sent to AI. Do not include private documents or payment details.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _prompt,
            enabled: !_loading,
            minLines: 5,
            maxLines: 8,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: 'Trip description *',
              errorText:
                  _prompt.text.isNotEmpty && _prompt.text.trim().length < 10
                  ? 'Enter at least 10 characters to generate a trip.'
                  : null,
              filled: false,
              fillColor: Colors.white,
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFC9D7DC)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try an example',
            style: TextStyle(color: _dark, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 9),
          for (final example in _examples)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                child: ListTile(
                  leading: const Icon(
                    Icons.auto_awesome_outlined,
                    color: _teal,
                  ),
                  title: Text(
                    example,
                    style: const TextStyle(color: _dark, fontSize: 14),
                  ),
                  trailing: const Icon(
                    Icons.north_east_rounded,
                    color: _muted,
                    size: 17,
                  ),
                  onTap: _loading
                      ? null
                      : () => setState(() {
                          _prompt.text = example;
                          _error = null;
                        }),
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (!_configured)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'AI planning is currently available on Android and iOS. You can still plan your trip manually.',
                style: TextStyle(color: _muted),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  _configured && !_loading && _prompt.text.trim().length >= 10
                  ? _generate
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
                backgroundColor: _teal,
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(
                _loading ? 'Preparing your trip...' : 'Generate my trip',
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextButton(
            onPressed: _loading
                ? null
                : () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (_) => const CreateTripScreen()),
                  ),
            child: const Text('Plan manually instead'),
          ),
        ],
      ),
    ),
  );
}
