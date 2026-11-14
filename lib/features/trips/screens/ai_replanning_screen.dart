import 'package:flutter/material.dart';

import '../models/replan_order.dart';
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
  final _controller = TextEditingController();
  final _service = AiReplanningService();
  ReplanPreview? _preview;
  String? _error;
  bool _loading = false;
  bool _applying = false;

  static const _examples = [
    ('Make this day more relaxed', Icons.spa_outlined),
    ('Optimize the route to reduce travel', Icons.route_outlined),
    ('Add a local restaurant or café', Icons.restaurant_outlined),
    ('Replace a stop with a museum', Icons.museum_outlined),
    ('Suggest more affordable alternatives', Icons.account_balance_wallet_outlined),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_controller.text.trim().isEmpty || _loading || _applying) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; _preview = null; });
    try {
      final result = await _service.generate(tripId: widget.trip.id,
        date: widget.date, request: _controller.text);
      if (mounted) setState(() => _preview = result);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is StateError
            ? error.message : 'Could not generate a preview. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply() async {
    final preview = _preview;
    if (preview == null || _applying || _loading) return;
    setState(() { _applying = true; _error = null; });
    try {
      await _service.apply(preview);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is StateError ? error.message : 'Could not save changes. Try again.';
          _preview = null;
        });
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Widget _stop(ReplanCandidate item, {bool proposed = false}) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Icon(item.locked ? Icons.lock_outline
        : proposed && item.activity == null ? Icons.add_circle_outline
        : Icons.place_outlined, color: teal),
    title: Text(item.title, style: const TextStyle(color: dark, fontWeight: FontWeight.w600)),
    subtitle: Text(item.locked ? 'Protected · ${item.activity!.time.isEmpty ? "Keep" : item.activity!.time}'
        : proposed && item.activity == null ? 'New place · ${item.category}'
        : item.category.isEmpty ? 'Activity' : item.category,
      style: const TextStyle(color: muted)),
  );

  @override
  Widget build(BuildContext context) {
    final date = MaterialLocalizations.of(context).formatFullDate(widget.date);
    final preview = _preview;
    final busy = _loading || _applying;
    return PopScope(
      canPop: !_applying,
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F7FA),
        appBar: AppBar(title: const Text('AI Trip Assistant'),
          backgroundColor: const Color(0xFFF0F7FA), foregroundColor: dark),
        body: SafeArea(child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.auto_awesome_rounded, size: 42, color: teal),
            const SizedBox(height: 10),
            const Text('Improve your day', style: TextStyle(color: dark,
              fontSize: 27, fontWeight: FontWeight.w900)),
            Text(date, style: const TextStyle(color: muted)),
            const SizedBox(height: 16),
            const Text('Tell Gemini what to change. Your other days, bookings, visited stops and fixed times stay protected.',
              style: TextStyle(color: muted, height: 1.4)),
            const SizedBox(height: 12),
            if (preview == null) ...[
              for (final example in _examples)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(color: Colors.white, borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      leading: Icon(example.$2, color: teal),
                      title: Text(example.$1),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: busy ? null : () => setState(() => _controller.text = example.$1),
                    )),
                ),
              const SizedBox(height: 8),
            ],
            TextField(controller: _controller, enabled: !busy,
              maxLength: 1000, maxLines: 3,
              onChanged: (_) => setState(() { _preview = null; _error = null; }),
              decoration: InputDecoration(hintText: 'Describe your changes…',
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
            const Text('Trip preferences, optional budget and place details are sent to Gemini. Prices and opening hours are not verified.',
              style: TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 12),
            if (_error != null)
              Padding(padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            FilledButton.icon(
              onPressed: busy || _controller.text.trim().isEmpty ? null : _generate,
              icon: _loading ? const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
              label: Text(_loading ? 'Preparing your preview…' : 'Preview changes'),
            ),
            if (preview != null) ...[
              const SizedBox(height: 24),
              const Text('Current itinerary', style: TextStyle(fontSize: 18,
                color: dark, fontWeight: FontWeight.w800)),
              if (preview.before.isEmpty) const Text('No planned stops.'),
              for (final item in preview.before) _stop(item),
              const Divider(height: 28),
              const Text('Proposed itinerary', style: TextStyle(fontSize: 18,
                color: dark, fontWeight: FontWeight.w800)),
              if (preview.order.ordered.isEmpty) const Text('A free day with no planned stops.'),
              for (final item in preview.order.ordered) _stop(item, proposed: true),
              if (preview.order.removed.isNotEmpty) ...[
                const Divider(height: 28),
                const Text('Will be archived (not deleted)', style: TextStyle(color: dark,
                  fontWeight: FontWeight.w700)),
                for (final item in preview.order.removed) _stop(item),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: busy ? null : _apply,
                icon: const Icon(Icons.check_rounded),
                label: Text(_applying ? 'Saving…' : 'Apply changes'),
              ),
              TextButton(onPressed: busy ? null : () => setState(() => _preview = null),
                child: const Text('Discard preview')),
            ],
          ],
        )),
      ),
    );
  }
}
