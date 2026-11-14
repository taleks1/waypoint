import 'package:flutter/material.dart';

import '../models/replan_order.dart';
import '../models/replan_place_type.dart';
import '../models/trip.dart';
import '../models/whole_trip_replan.dart';
import '../services/ai_replanning_service.dart';

class WholeTripReplanningScreen extends StatefulWidget {
  const WholeTripReplanningScreen({super.key, required this.trip});
  final Trip trip;

  @override
  State<WholeTripReplanningScreen> createState() => _WholeTripReplanningScreenState();
}

class _WholeTripReplanningScreenState extends State<WholeTripReplanningScreen> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _background = Color(0xFFF0F7FA);

  final _service = AiReplanningService();
  final _controller = TextEditingController();
  WholeTripAction _action = WholeTripAction.reorganize;
  ReplanPlaceType _type = ReplanPlaceType.automatic;
  WholeTripDraft? _draft;
  WholeTripPreview? _preview;
  final _selected = <String>{};
  bool _loading = false;
  bool _saving = false;
  String? _error;

  bool get _busy => _loading || _saving;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _hint => switch (_action) {
    WholeTripAction.reorganize => 'e.g. Move some activities from Day 2 to Day 4.',
    WholeTripAction.relax => 'e.g. Keep mornings free and make afternoons less busy.',
    WholeTripAction.add => 'e.g. More beaches or nightlife.',
  };

  IconData _icon(WholeTripAction action) => switch (action) {
    WholeTripAction.reorganize => Icons.route_outlined,
    WholeTripAction.relax => Icons.spa_outlined,
    WholeTripAction.add => Icons.add_location_alt_outlined,
  };

  Future<void> _prepare() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      final draft = await _service.prepareWholeTrip(tripId: widget.trip.id,
        action: _action, request: _controller.text.trim(), type: _type);
      if (!mounted) return;
      if (draft.action == WholeTripAction.add) {
        setState(() { _draft = draft; _selected.clear(); });
      } else {
        final preview = await _service.generateWholeTrip(draft);
        if (mounted) {
          setState(() { _draft = draft; _preview = preview; });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is StateError
            ? error.message : 'Could not prepare your trip. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _generate() async {
    final draft = _draft;
    if (_busy || draft == null || _selected.isEmpty) return;
    setState(() { _loading = true; _error = null; });
    try {
      final preview = await _service.generateWholeTrip(draft,
        selectedIds: Set.of(_selected));
      if (mounted) setState(() => _preview = preview);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is StateError ? error.message : 'Could not prepare your plan.';
          _draft = null;
          _selected.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply() async {
    final preview = _preview;
    if (preview == null || _busy || preview.changedDays.isEmpty) return;
    setState(() { _saving = true; _error = null; });
    try {
      await _service.applyWholeTrip(preview);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is StateError ? error.message : 'Could not save changes. Try again.';
          _preview = null;
          _draft = null;
          _selected.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _back() {
    if (_busy) return;
    if (_preview != null || _draft != null) {
      setState(() {
        if (_preview != null && _action == WholeTripAction.add) {
          _preview = null;
        } else {
          _preview = null;
          _draft = null;
          _selected.clear();
        }
        _error = null;
      });
    } else {
      Navigator.pop(context);
    }
  }

  Widget _heading(String title, String subtitle) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(color: _dark, fontSize: 27,
        fontWeight: FontWeight.w800, height: 1.15)),
      const SizedBox(height: 6),
      Text(subtitle, style: const TextStyle(color: _muted, height: 1.4)),
    ],
  );

  Widget _errorText() => _error == null ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 12),
          child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)));

  Widget _requestPage() => ListView(
    key: const ValueKey('request'),
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
    children: [
      _heading('Improve your entire trip', widget.trip.destination),
      const SizedBox(height: 20),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final action in WholeTripAction.values)
          ChoiceChip(
            avatar: Icon(_icon(action), color: _teal, size: 18),
            label: Text(action.label),
            selected: _action == action,
            showCheckmark: false,
            selectedColor: const Color(0xFFD5EDEF),
            backgroundColor: Colors.white,
            labelStyle: const TextStyle(color: _dark, fontWeight: FontWeight.w600),
            onSelected: _busy ? null : (_) => setState(() {
              _action = action;
              _error = null;
            }),
          ),
      ]),
      const SizedBox(height: 24),
      if (_action == WholeTripAction.add) ...[
        const Text('Type of place', style: TextStyle(color: _dark, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        DropdownButtonFormField<ReplanPlaceType>(
          initialValue: _type,
          isExpanded: true,
          decoration: InputDecoration(filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
          items: [
            for (final type in ReplanPlaceType.values)
              DropdownMenuItem(value: type, child: Text(type.label)),
          ],
          onChanged: _busy ? null : (value) {
            if (value != null) setState(() => _type = value);
          },
        ),
        const SizedBox(height: 16),
      ],
      const Text('Any preferences? (optional)', style: TextStyle(color: _dark,
        fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      TextField(
        controller: _controller, enabled: !_busy, maxLength: 1000, maxLines: 4,
        onChanged: (_) => setState(() => _error = null),
        decoration: InputDecoration(hintText: _hint, filled: true,
          fillColor: Colors.white, counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
      ),
      _errorText(),
      const SizedBox(height: 18),
      const Text('Past days, visited places, bookings and fixed times stay protected.',
        style: TextStyle(color: _muted, fontSize: 12, height: 1.4)),
      const SizedBox(height: 8),
      const Text('Your trip preferences and place details are sent to Gemini. '
        'Opening hours and prices are not verified.',
        style: TextStyle(color: _muted, fontSize: 11, height: 1.4)),
    ],
  );

  Widget _suggestionsPage(WholeTripDraft draft) => ListView(
    key: const ValueKey('suggestions'),
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
    children: [
      _heading('Choose new places', 'Select the places you want to include.'),
      const SizedBox(height: 12),
      for (final place in draft.suggestions)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: _selected.contains(place.id) ? const Color(0xFFD5EDEF) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: CheckboxListTile(
              value: _selected.contains(place.id),
              activeColor: _teal,
              title: Text(place.name, style: const TextStyle(color: _dark, fontWeight: FontWeight.w700)),
              subtitle: Text([place.category, place.address].where((v) => v.isNotEmpty).join('\n'),
                style: const TextStyle(color: _muted, fontSize: 12)),
              controlAffinity: ListTileControlAffinity.trailing,
              onChanged: _busy ? null : (checked) => setState(() {
                if (checked == true) {
                  _selected.add(place.id);
                } else {
                  _selected.remove(place.id);
                }
              }),
            ),
          ),
        ),
      const SizedBox(height: 6),
      Text('${_selected.length} selected · Existing places will stay on their days.',
        style: const TextStyle(color: _muted, fontSize: 12)),
      _errorText(),
    ],
  );

  Widget _stop(WholeTripStop stop, DateTime start) {
    final item = stop.candidate;
    final activity = item.activity;
    final moved = activity != null && WholeTripPlan.dayNumber(start, activity.date) != stop.day;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: CircleAvatar(radius: 14, backgroundColor: const Color(0xFFE0F1F2),
        child: Text('${stop.position + 1}', style: const TextStyle(color: _teal, fontSize: 12))),
      title: Text(item.title, style: const TextStyle(color: _dark, fontWeight: FontWeight.w600)),
      subtitle: activity?.time.isNotEmpty == true ? Text(activity!.time)
        : moved ? Text('From Day ${WholeTripPlan.dayNumber(start, activity.date)}')
        : null,
      trailing: item.locked ? const Icon(Icons.lock_outline, size: 17, color: _muted)
          : activity == null ? const Text('New', style: TextStyle(color: _teal,
              fontSize: 12, fontWeight: FontWeight.w700)) : null,
    );
  }

  Widget _dayCard(WholeTripPreview preview, int day, bool expanded) {
    final start = preview.draft.trip.startDate;
    final before = WholeTripPlan.onDay(preview.draft.before, start, day);
    final stops = preview.plan.stopsOnDay(day);
    final date = MaterialLocalizations.of(context).formatMediumDate(WholeTripPlan.dateFor(start, day));
    final archived = preview.plan.removed.where((item) =>
      WholeTripPlan.dayNumber(start, item.activity!.date) == day).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white, borderRadius: BorderRadius.circular(16),
        child: ExpansionTile(
          key: ValueKey('whole-day-$day'),
          initiallyExpanded: expanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text('Day $day · $date', style: const TextStyle(color: _dark, fontWeight: FontWeight.w700)),
          subtitle: Text('${before.length} → ${stops.length} activities',
            style: const TextStyle(color: _muted, fontSize: 12)),
          children: [
            if (stops.isEmpty)
              const Padding(padding: EdgeInsets.all(16), child: Text('Free day')),
            for (final stop in stops) _stop(stop, start),
            if (archived.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text('Archived: ${archived.map((item) => item.title).join(', ')}',
                  style: const TextStyle(color: _muted, fontSize: 12)),
              ),
            ExpansionTile(
              title: const Text('View original day', style: TextStyle(color: _muted, fontSize: 13)),
              children: [
                if (before.isEmpty) const Padding(padding: EdgeInsets.all(12),
                  child: Text('No planned activities.')),
                for (final item in before)
                  ListTile(dense: true, title: Text(item.title),
                    subtitle: item.activity!.time.isEmpty ? null : Text(item.activity!.time)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewPage(WholeTripPreview preview) {
    final changed = preview.changedDays;
    final plan = preview.plan;
    final moved = plan.movedCount(preview.draft.trip.startDate);
    final summary = [
      if (moved > 0) '$moved moved',
      if (plan.addedCount > 0) '${plan.addedCount} added',
      if (plan.removed.isNotEmpty) '${plan.removed.length} archived',
      if (changed.isNotEmpty && moved == 0 && plan.addedCount == 0 && plan.removed.isEmpty)
        'Route order updated',
    ].join(' · ');
    return ListView(
      key: const ValueKey('preview'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        _heading('Your updated trip', widget.trip.destination),
        const SizedBox(height: 16),
        Text(changed.isEmpty ? 'No changes suggested. Try another request.'
            : '${changed.length} days updated', style: const TextStyle(
              color: _teal, fontSize: 17, fontWeight: FontWeight.w700)),
        if (summary.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(summary, style: const TextStyle(color: _muted, fontSize: 13)),
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < changed.length; i++)
          _dayCard(preview, changed[i], i == 0),
        if (changed.isNotEmpty)
          const Text('Only the changed days are shown. Nothing is saved until you apply.',
            style: TextStyle(color: _muted, fontSize: 12, height: 1.4)),
      ],
    );
  }

  Widget _footer(WholeTripPreview? preview, WholeTripDraft? draft) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: double.infinity, child: FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : preview != null
            ? (preview.changedDays.isEmpty ? null : _apply)
            : draft != null ? (_selected.isEmpty ? null : _generate) : _prepare,
          icon: _busy ? const SizedBox(width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(preview == null ? Icons.auto_awesome_rounded : Icons.check_rounded),
          label: Text(_saving ? 'Saving…' : _loading ? 'Preparing your plan…'
            : preview != null ? 'Apply changes'
            : draft == null && _action == WholeTripAction.add ? 'Find suggestions' : 'Preview changes'),
        )),
        if (preview != null || draft != null)
          TextButton(onPressed: _busy ? null : _back,
            child: Text(preview != null && _action == WholeTripAction.add
              ? 'Back to suggestions' : 'Back to request')),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final draft = _draft;
    return PopScope(
      canPop: !_busy && preview == null && draft == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && (preview != null || draft != null)) _back();
      },
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _background, foregroundColor: _dark,
          title: Text(preview != null ? 'Review trip' : draft != null
            ? 'Suggested places' : 'AI Trip Assistant'),
          leading: IconButton(onPressed: _busy ? null : _back,
            icon: const Icon(Icons.arrow_back_rounded)),
        ),
        body: SafeArea(bottom: false, child: Column(children: [
          Expanded(child: preview != null ? _previewPage(preview)
            : draft != null ? _suggestionsPage(draft) : _requestPage()),
          _footer(preview, draft),
        ])),
      ),
    );
  }
}
