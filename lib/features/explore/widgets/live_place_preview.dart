import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/native_google_places_service.dart';

/// Live display only: Google details are never copied to saved trip models.
class LivePlaceData extends StatefulWidget {
  const LivePlaceData({super.key, required this.name, required this.latitude,
    required this.longitude, required this.address, required this.builder,
    this.active = true});
  final String name, address;
  final double? latitude, longitude;
  final bool active;
  final Widget Function(BuildContext, Future<Map<String, dynamic>?>?) builder;

  @override
  State<LivePlaceData> createState() => _LivePlaceDataState();
}

class _LivePlaceDataState extends State<LivePlaceData> {
  Future<Map<String, dynamic>?>? _details;

  void _load() {
    final lat = widget.latitude, lon = widget.longitude;
    if (!widget.active || !NativeGooglePlacesService.supported ||
        lat == null || lon == null || widget.name.trim().isEmpty) {
      _details = null;
      return;
    }
    _details = _fetch(lat, lon);
  }

  Future<Map<String, dynamic>?> _fetch(double lat, double lon) async {
    try {
      return await NativeGooglePlacesService().details(name: widget.name,
        latitude: lat, longitude: lon, address: widget.address);
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LivePlaceData oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name || oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude || oldWidget.address != widget.address ||
        oldWidget.active != widget.active) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _details);
}

class LivePlacePreview extends StatelessWidget {
  const LivePlacePreview({super.key, required this.details, required this.fallbackUrl,
    this.width = 100, this.height = 92});
  final Future<Map<String, dynamic>?>? details;
  final String fallbackUrl;
  final double width, height;

  static const _teal = Color(0xFF087E8B);
  static const _creditStyle = TextStyle(fontSize: 12, color: Color(0xFF526570));

  Future<void> _open(String? url) async {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // The current card remains available.
    }
  }

  Widget _credit(String name, [String? url]) => InkWell(
    onTap: url == null || url.isEmpty ? null : () => _open(url),
    child: Text(name, style: _creditStyle.copyWith(
      decoration: url == null || url.isEmpty ? null : TextDecoration.underline)),
  );

  List<Widget> _credits(Object? value) {
    if (value is! Map) return [];
    final label = value['text']?.toString() ?? '';
    return [
      if (label.isNotEmpty) _credit(label),
      for (final link in (value['links'] as List? ?? []))
        if (link is Map) _credit(link['name']?.toString() ?? 'Source', link['url']?.toString()),
    ];
  }

  Widget _placeholder(bool loading) => ColoredBox(
    color: const Color(0xFFE4F1F4),
    child: Center(child: loading
      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: _teal))
      : const Icon(Icons.place_outlined, size: 30, color: _teal)),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: details,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final googleUrl = data?['photoUrl']?.toString() ?? '';
      final hasGooglePhoto = googleUrl.startsWith('https://');
      final url = hasGooglePhoto ? googleUrl : fallbackUrl;
      final rating = data?['rating'] as num?;
      return SizedBox(width: width, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(borderRadius: BorderRadius.circular(13), child: SizedBox(
            width: width, height: height,
            child: url.isEmpty ? _placeholder(snapshot.connectionState == ConnectionState.waiting)
              : Image.network(url, fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _placeholder(false)),
          )),
          if (data != null) ...[
            const SizedBox(height: 4),
            _credit('Google Maps', data['mapsUrl']?.toString()),
            if (rating != null) Text('★ ${rating.toStringAsFixed(1)}', style: const TextStyle(
              fontSize: 12, color: _teal, fontWeight: FontWeight.w700)),
            if (data['ratingCount'] != null) Text('${data['ratingCount']} ratings', style: _creditStyle),
            if (hasGooglePhoto) ...[
              ..._credits(data['photoCredit']),
              for (final author in (data['authors'] as List? ?? []))
                if (author is Map) _credit(author['name']?.toString() ?? 'Photo contributor',
                  author['url']?.toString()),
            ],
            for (final credit in (data['credits'] as List? ?? [])) ..._credits(credit),
          ],
        ],
      ));
    },
  );
}
