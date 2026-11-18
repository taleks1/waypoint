import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'google_place_details_sheet.dart';

/// Live Google results only. The add callback must save independent data.
class GoogleExploreCard extends StatefulWidget {
  const GoogleExploreCard({super.key, required this.place, required this.category,
    required this.loadPhoto, this.onAdd, this.onSave,
    this.locationLabel = '', this.saved = false, this.compact = false});
  final Map<String, dynamic> place;
  final String category;
  final String locationLabel;
  final Future<Map<String, dynamic>?> Function() loadPhoto;
  final Future<void> Function()? onAdd;
  final Future<void> Function()? onSave;
  final bool saved;
  final bool compact;

  @override
  State<GoogleExploreCard> createState() => _GoogleExploreCardState();
}

class _GoogleExploreCardState extends State<GoogleExploreCard> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  late final Future<Map<String, dynamic>?> _photo;
  bool _adding = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _photo = widget.loadPhoto();
  }

  Future<void> _open(String? link) async {
    final uri = Uri.tryParse(link ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Keep the user in Explore if a source link cannot open.
    }
  }

  List<Widget> _credits(Object? raw) {
    if (raw is! Map) return [];
    final text = raw['text']?.toString() ?? '';
    return [
      if (text.isNotEmpty) Text(text, style: const TextStyle(fontSize: 12)),
      for (final link in (raw['links'] as List? ?? []))
        if (link is Map) InkWell(onTap: () => _open(link['url']?.toString()),
          child: Text(link['name']?.toString() ?? 'Source',
            style: const TextStyle(fontSize: 12, color: _teal, decoration: TextDecoration.underline))),
    ];
  }

  void _details() {
    final p = widget.place;
    showGooglePlaceDetails(context, name: p['name'] as String,
      latitude: (p['latitude'] as num).toDouble(), longitude: (p['longitude'] as num).toDouble(),
      address: p['address']?.toString() ?? '', googleId: p['id'] as String,
      loadedDetails: _photo.then((photo) => <String, dynamic>{...p, ...?photo}));
  }

  Future<void> _add() async {
    if (_adding || widget.onAdd == null) return;
    setState(() => _adding = true);
    try {
      await widget.onAdd!();
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _save() async {
    if (_saving || widget.onSave == null) return;
    setState(() => _saving = true);
    try {
      await widget.onSave!();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.place;
    final rating = p['rating'] as num?;
    final hours = (p['hours'] as List? ?? []).whereType<String>().toList();
    final address = p['address']?.toString() ?? '';
    final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FutureBuilder<Map<String, dynamic>?>(
          future: _photo,
          builder: (context, snapshot) {
            final data = snapshot.data;
            final url = data?['photoUrl']?.toString() ?? '';
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(onTap: _details, child: SizedBox(
                height: widget.compact ? 135 : 182, width: double.infinity,
                child: url.startsWith('https://')
                    ? Image.network(url, fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(false))
                    : _placeholder(snapshot.connectionState == ConnectionState.waiting),
              )),
              if (url.startsWith('https://'))
                Padding(padding: const EdgeInsets.fromLTRB(14, 5, 14, 0), child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ..._credits(data?['photoCredit']),
                    for (final author in (data?['authors'] as List? ?? []))
                      if (author is Map) InkWell(onTap: () => _open(author['url']?.toString()),
                        child: Text(author['name']?.toString() ?? 'Photo contributor',
                          style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline))),
                  ],
                )),
            ]);
          },
        ),
        Padding(padding: EdgeInsets.all(widget.compact ? 11 : 15), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: InkWell(onTap: _details, child: Text(p['name'] as String,
                maxLines: widget.compact ? 2 : 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: widget.compact ? 15 : 20,
                  color: _dark, fontWeight: FontWeight.w800)))),
              if (widget.onAdd != null) IconButton(
                tooltip: 'Add to itinerary', onPressed: _adding ? null : _add,
                icon: _adding ? const SizedBox(width: 20, height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_circle_rounded, color: _teal, size: 30)),
              if (widget.onSave != null)
                IconButton(
                  tooltip: widget.saved ? 'Remove from Saved' : 'Save place',
                  onPressed: _saving ? null : _save,
                  icon: _saving
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(widget.saved
                        ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: widget.saved ? _teal : const Color(0xFF71838D)),
                ),
            ]),
            Text(widget.category, style: const TextStyle(color: _teal, fontWeight: FontWeight.w600)),
            const SizedBox(height: 7),
            if (rating != null) Row(children: [
              const Icon(Icons.star_rounded, color: Color(0xFFE7A52C), size: 20),
              const SizedBox(width: 4),
              Expanded(child: Text('${rating.toStringAsFixed(1)} · ${p['ratingCount'] ?? '—'} ratings',
                style: const TextStyle(color: _dark, fontWeight: FontWeight.w600))),
            ]),
            if (widget.locationLabel.isNotEmpty || address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Row(children: [
                  const Icon(Icons.location_on_outlined,
                    color: Color(0xFF527487), size: 14),
                  const SizedBox(width: 4),
                  Expanded(child: Text(
                    widget.locationLabel.isNotEmpty
                      ? widget.locationLabel : address,
                    maxLines: widget.compact ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF527487), fontSize: 12))),
                ]),
              ),
            if (p['status'] == 'CLOSED_TEMPORARILY')
              const Text('Temporarily closed', style: TextStyle(color: Colors.red)),
            if (!widget.compact && hours.isNotEmpty) ...[
              const SizedBox(height: 8),
              InkWell(onTap: _details, child: Row(children: [
                const Icon(Icons.access_time_rounded, color: _teal, size: 17),
                const SizedBox(width: 6),
                Expanded(child: Text(hours.first, style: const TextStyle(color: _teal))),
              ])),
            ],
            for (final credit in (p['credits'] as List? ?? [])) ..._credits(credit),
            if (!widget.compact) ...[
              const SizedBox(height: 8),
              _footer(),
            ],
          ],
        )),
      ]);
    return Card(
      margin: EdgeInsets.zero, color: Colors.white, elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFDCE9EE))),
      child: widget.compact
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: SingleChildScrollView(child: content)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: _footer()),
          ])
        : content,
    );
  }

  Widget _footer() {
    const attribution = Text('Google Maps',
      style: TextStyle(color: Color(0xFF5E5E5E),
        fontSize: 12, fontWeight: FontWeight.w400));
    final details = TextButton(
      onPressed: _details,
      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
      child: const Text('View details', textAlign: TextAlign.center),
    );
    // Keep attribution and the action readable even on narrow carousel cards
    // or with larger accessibility text. Wrap instead of overflowing a Row.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [attribution, details],
    );
  }

  Widget _placeholder(bool loading) => ColoredBox(
    color: const Color(0xFFE4F1F4),
    child: Center(child: loading ? const CircularProgressIndicator(color: _teal)
      : const Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.photo_outlined, color: _teal, size: 38),
          SizedBox(height: 5), Text('Photo unavailable', style: TextStyle(color: _dark)),
        ])),
  );
}
