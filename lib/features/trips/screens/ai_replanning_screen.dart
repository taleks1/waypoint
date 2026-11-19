import 'package:flutter/material.dart';

import '../models/itinerary_activity.dart';
import '../models/replan_order.dart';
import '../models/replan_place_type.dart';
import '../models/trip.dart';
import '../services/ai_replanning_service.dart';

class AiReplanningScreen extends StatefulWidget {
  const AiReplanningScreen({super.key, required this.trip, required this.date});

  final Trip trip;
  final DateTime date;

  @override
  State<AiReplanningScreen> createState() => _AiReplanningScreenState();
}

class _AiReplanningScreenState extends State<AiReplanningScreen> {
  static const teal = Color(0xFF087E8B);
  static const dark = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const background = Color(0xFFF8FAFB);

  final _controller = TextEditingController();
  final _service = AiReplanningService();
  ReplanAction? _action;
  String? _replacementId;
  List<ItineraryActivity> _dayActivities = [];
  ReplanPreview? _preview;
  ReplanSuggestions? _suggestions;
  ReplanPlaceType _placeType = ReplanPlaceType.automatic;
  String? _selectedPlaceId;
  String? _error;
  String? _dayError;
  bool _loadingDay = true;
  bool _loading = false;
  bool _applying = false;

  bool get _busy => _loading || _applying;

  bool get _choosesPlace =>
      _action == ReplanAction.add || _action == ReplanAction.replace;

  List<ItineraryActivity> get _replaceable => _dayActivities
      .where((item) => !ReplanCandidate.isProtected(item))
      .toList();

  ItineraryActivity? get _replacement {
    for (final item in _replaceable) {
      if (item.id == _replacementId) return item;
    }
    return null;
  }

  bool get _canGenerate =>
      !_busy &&
      !_loadingDay &&
      _dayError == null &&
      _action != null &&
      (_action != ReplanAction.replace || _replacement != null) &&
      (_action != ReplanAction.custom || _controller.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _loadDay();
  }

  Future<void> _loadDay() async {
    setState(() {
      _loadingDay = true;
      _dayError = null;
    });
    try {
      final activities = await _service.loadDay(widget.trip.id, widget.date);
      if (!mounted) return;
      setState(() {
        _dayActivities = activities;
        if (_replacement == null) _replacementId = null;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _dayError = error is StateError
              ? error.message
              : 'Could not load this day. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingDay = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  IconData _icon(ReplanAction action) => switch (action) {
    ReplanAction.replace => Icons.swap_horiz_rounded,
    ReplanAction.add => Icons.add_location_alt_outlined,
    ReplanAction.optimize => Icons.route_outlined,
    ReplanAction.relax => Icons.spa_outlined,
    ReplanAction.custom => Icons.edit_note_rounded,
  };

  void _selectAction(ReplanAction action) {
    setState(() {
      _action = action;
      _error = null;
      _placeType = ReplanPlaceType.automatic;
      if (action != ReplanAction.replace) _replacementId = null;
    });
  }

  Future<void> _pickReplacement() async {
    if (_replaceable.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .55,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Which place do you want to replace?',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: dark,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Fixed times, bookings and visited places are protected.',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: _replaceable.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final item = _replaceable[i];
                    return ListTile(
                      leading: const Icon(Icons.place_outlined, color: teal),
                      title: Text(item.title),
                      subtitle: item.category == null
                          ? null
                          : Text(item.category!),
                      trailing: Icon(
                        item.id == _replacementId
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: teal,
                      ),
                      onTap: () => Navigator.pop(sheetContext, item.id),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _replacementId = selected;
      _error = null;
    });
  }

  Future<void> _generate() async {
    if (!_canGenerate) return;
    final action = _action!;
    final request = _controller.text.trim();
    // Guide free-text replacement requests into explicit target selection.
    if (action == ReplanAction.custom &&
        RegExp(
          r'\b(replace|swap|substitute)\b|замен|zameni|zamen',
          caseSensitive: false,
        ).hasMatch(request)) {
      _selectAction(ReplanAction.replace);
      setState(() => _error = 'Choose the exact place you want to replace.');
      await _pickReplacement();
      return;
    }
    if (action == ReplanAction.custom &&
        RegExp(
          r'\b(add|include)\b|додад|dodad',
          caseSensitive: false,
        ).hasMatch(request)) {
      _selectAction(ReplanAction.add);
      await _generate();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_choosesPlace) {
        final result = await _service.suggest(
          tripId: widget.trip.id,
          date: widget.date,
          request: request,
          action: action,
          replacementId: _replacementId,
          type: _placeType,
        );
        if (mounted) {
          setState(() {
            _suggestions = result;
            _selectedPlaceId = null;
          });
        }
      } else {
        final result = await _service.generate(
          tripId: widget.trip.id,
          date: widget.date,
          request: request,
          action: action,
          replacementId: _replacementId,
        );
        if (mounted) setState(() => _preview = result);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is StateError
              ? error.message
              : 'Could not generate a preview. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _discard() {
    setState(() {
      if (_preview != null) {
        _preview = null;
      } else {
        _suggestions = null;
        _selectedPlaceId = null;
      }
      _error = null;
    });
  }

  Future<void> _apply() async {
    final preview = _preview;
    if (preview == null || _busy || !preview.order.hasChanges(preview.before)) {
      return;
    }
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      await _service.apply(preview);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is StateError
              ? error.message
              : 'Could not save changes. Try again.';
          _preview = null;
          _suggestions = null;
          _selectedPlaceId = null;
        });
        await _loadDay();
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Widget _heading(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: dark,
          fontSize: 27,
          fontWeight: FontWeight.w800,
          height: 1.15,
        ),
      ),
      const SizedBox(height: 6),
      Text(subtitle, style: const TextStyle(color: muted, height: 1.4)),
    ],
  );

  Widget _errorText(String message) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _requestPage() {
    final action = _action;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(widget.date);
    return ListView(
      key: const ValueKey('request'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        _heading('What would you like to change?', date),
        const SizedBox(height: 22),
        if (_loadingDay)
          const Center(child: CircularProgressIndicator())
        else if (_dayError != null) ...[
          _errorText(_dayError!),
          TextButton(onPressed: _loadDay, child: const Text('Retry')),
        ] else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in ReplanAction.values)
                ChoiceChip(
                  avatar: Icon(_icon(option), size: 18, color: teal),
                  label: Text(option.label),
                  selected: action == option,
                  showCheckmark: false,
                  selectedColor: const Color(0xFFD5EDEF),
                  backgroundColor: Colors.white,
                  labelStyle: const TextStyle(
                    color: dark,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: _busy ? null : (_) => _selectAction(option),
                ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 24),
            if (action == ReplanAction.replace) ...[
              const Text(
                'Place to replace',
                style: TextStyle(color: dark, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  leading: const Icon(Icons.place_outlined, color: teal),
                  title: Text(_replacement?.title ?? 'Choose a place'),
                  trailing: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: teal,
                  ),
                  onTap: _busy || _replaceable.isEmpty
                      ? null
                      : _pickReplacement,
                ),
              ),
              if (_replaceable.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'No flexible places to replace on this day.',
                    style: TextStyle(color: muted),
                  ),
                ),
              const SizedBox(height: 20),
            ],
            if (_choosesPlace) ...[
              const Text(
                'Type of place',
                style: TextStyle(color: dark, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<ReplanPlaceType>(
                key: ValueKey(action),
                initialValue: _placeType,
                isExpanded: true,
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.white,
                  border: UnderlineInputBorder(),
                ),
                items: [
                  for (final type in ReplanPlaceType.values)
                    DropdownMenuItem(value: type, child: Text(type.label)),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _placeType = value);
                      },
              ),
              const SizedBox(height: 16),
            ],
            Text(
              action == ReplanAction.custom
                  ? 'Your request'
                  : 'Any preferences? (optional)',
              style: const TextStyle(color: dark, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              enabled: !_busy,
              maxLength: 1000,
              maxLines: 3,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: action == ReplanAction.custom
                    ? 'Your request'
                    : 'Preferences (optional)',
                filled: false,
                fillColor: Colors.white,
                border: UnderlineInputBorder(),
                counterText: '',
              ),
            ),
          ],
          if (_error != null) _errorText(_error!),
          const SizedBox(height: 22),
          const Text(
            'Only this day changes. You can go beyond your original interests and travel pace. Bookings and fixed times stay protected.',
            style: TextStyle(color: muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 8),
          const Text(
            'Trip preferences, optional budget and place details are sent to AI. Prices and opening hours are not verified.',
            style: TextStyle(color: muted, fontSize: 11, height: 1.4),
          ),
        ],
      ],
    );
  }

  Widget _stop(ReplanCandidate item, int index, {bool proposed = true}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: const Color(0xFFE0F1F2),
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  color: teal,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      color: dark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.activity?.time.isNotEmpty == true ||
                      item.category.isNotEmpty)
                    Text(
                      item.activity?.time.isNotEmpty == true
                          ? item.activity!.time
                          : item.category,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                ],
              ),
            ),
            if (item.locked)
              const Icon(Icons.lock_outline, size: 17, color: muted)
            else if (proposed && item.activity == null)
              const Text(
                'New',
                style: TextStyle(
                  color: teal,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      );

  Widget _stopsCard(List<ReplanCandidate> stops, {bool proposed = true}) =>
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            for (var i = 0; i < stops.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
              _stop(stops[i], i, proposed: proposed),
            ],
          ],
        ),
      );

  Widget _previewPage(ReplanPreview preview) {
    final order = preview.order;
    final changed = order.hasChanges(preview.before);
    final summary = [
      if (order.added.isNotEmpty) '${order.added.length} added',
      if (order.removed.isNotEmpty) '${order.removed.length} archived',
      if (changed && order.added.isEmpty && order.removed.isEmpty)
        'Route reordered',
    ].join(' · ');
    return ListView(
      key: const ValueKey('preview'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        _heading(
          'Your new plan',
          MaterialLocalizations.of(context).formatMediumDate(widget.date),
        ),
        const SizedBox(height: 16),
        Text(
          changed ? summary : 'No changes suggested. Try another request.',
          style: const TextStyle(color: teal, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        if (order.ordered.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'A free day with no planned stops.',
              style: TextStyle(color: muted),
            ),
          )
        else
          _stopsCard(order.ordered),
        if (order.removed.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Archived: ${order.removed.map((item) => item.title).join(', ')}',
            style: const TextStyle(color: muted, fontSize: 13, height: 1.4),
          ),
        ],
        const SizedBox(height: 10),
        Material(
          color: Colors.transparent,
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text(
              'View original plan',
              style: TextStyle(color: dark, fontWeight: FontWeight.w600),
            ),
            children: [
              if (preview.before.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No planned stops.'),
                )
              else
                _stopsCard(preview.before, proposed: false),
            ],
          ),
        ),
        if (changed)
          const Text(
            'Nothing is saved until you apply the changes.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
      ],
    );
  }

  Widget _suggestionsPage(ReplanSuggestions suggestions) => ListView(
    key: const ValueKey('suggestions'),
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
    children: [
      _heading(
        'Choose a place',
        (widget.trip.destinationForDate(widget.date)?.displayName ??
            widget.trip.destination),
      ),
      const SizedBox(height: 8),
      Text(
        '${suggestions.places.length} matching suggestions · ${suggestions.type.label}',
        style: const TextStyle(color: teal, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 16),
      for (final place in suggestions.places)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: _selectedPlaceId == place.id
                ? const Color(0xFFD5EDEF)
                : Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              leading: const Icon(Icons.place_outlined, color: teal),
              title: Text(
                place.name,
                style: const TextStyle(
                  color: dark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                [
                  place.category,
                  place.address,
                ].where((value) => value.isNotEmpty).join('\n'),
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              trailing: Icon(
                _selectedPlaceId == place.id
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: teal,
              ),
              onTap: () => setState(() => _selectedPlaceId = place.id),
            ),
          ),
        ),
      const SizedBox(height: 8),
      const Text(
        'Choose one place to preview your updated day. Existing stops stay in place when adding.',
        style: TextStyle(color: muted, fontSize: 12, height: 1.4),
      ),
    ],
  );

  void _previewSelection() {
    final suggestions = _suggestions;
    final id = _selectedPlaceId;
    if (suggestions == null || id == null) return;
    setState(() => _preview = suggestions.select(id));
  }

  Widget _footer(ReplanPreview? preview) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: preview != null
                  ? (_busy || !preview.order.hasChanges(preview.before)
                        ? null
                        : _apply)
                  : _suggestions != null
                  ? (_selectedPlaceId == null ? null : _previewSelection)
                  : (_canGenerate ? _generate : null),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      preview == null
                          ? Icons.auto_awesome_rounded
                          : Icons.check_rounded,
                    ),
              label: Text(
                preview != null
                    ? (_applying ? 'Saving…' : 'Apply changes')
                    : _suggestions != null
                    ? 'Preview changes'
                    : _loading
                    ? 'Finding places…'
                    : _choosesPlace
                    ? 'Find suggestions'
                    : 'Preview changes',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ),
          if (preview != null || _suggestions != null)
            TextButton(
              onPressed: _busy ? null : _discard,
              child: Text(
                preview != null && _suggestions != null
                    ? 'Back to suggestions'
                    : 'Back to request',
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return PopScope(
      canPop: !_applying && preview == null && _suggestions == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_applying && (preview != null || _suggestions != null)) {
          _discard();
        }
      },
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          title: Text(
            preview != null
                ? 'Review changes'
                : _suggestions != null
                ? 'Suggested places'
                : 'AI Trip Assistant',
          ),
          backgroundColor: background,
          foregroundColor: dark,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _applying
                ? null
                : () {
                    if (preview != null || _suggestions != null) {
                      _discard();
                    } else {
                      Navigator.pop(context);
                    }
                  },
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: preview != null
                    ? _previewPage(preview)
                    : _suggestions != null
                    ? _suggestionsPage(_suggestions!)
                    : _requestPage(),
              ),
              _footer(preview),
            ],
          ),
        ),
      ),
    );
  }
}
