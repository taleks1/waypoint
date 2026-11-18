import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/native_google_places_service.dart';

/// Live display only: Google details are never copied to saved trip models.
class LivePlaceData extends StatefulWidget {
  const LivePlaceData({super.key, required this.name, required this.latitude,
    required this.longitude, required this.address, required this.builder,
    this.active = true, this.googlePlaceId});
  final String name, address;
  final String? googlePlaceId;
  final double? latitude, longitude;
  final bool active;
  final Widget Function(BuildContext, Future<Map<String, dynamic>?>?,
      Future<Map<String, dynamic>?>?) builder;

  @override
  State<LivePlaceData> createState() => _LivePlaceDataState();
}

class _LivePlaceDataState extends State<LivePlaceData> {
  Future<Map<String, dynamic>?>? _details;
  Future<Map<String, dynamic>?>? _photoDetails;

  void _load() {
    final lat = widget.latitude, lon = widget.longitude;
    final knownId = widget.googlePlaceId?.trim() ?? '';
    if (!widget.active || !NativeGooglePlacesService.supported ||
        (knownId.isEmpty &&
          (lat == null || lon == null || widget.name.trim().isEmpty))) {
      _details = null;
      _photoDetails = null;
      return;
    }
    _details = knownId.isNotEmpty
      ? _fetchById(knownId)
      : _fetch(lat!, lon!);
    _photoDetails = _details!.then((data) async {
      if (data == null) return null;
      final token = data['photoToken']?.toString() ?? '';
      if (token.isEmpty) return data;
      final photo = await NativeGooglePlacesService().detailPhoto(token);
      return <String, dynamic>{...data, ...?photo};
    });
  }

  Future<Map<String, dynamic>?> _fetchById(String googleId) async {
    try {
      return await NativeGooglePlacesService().detailsById(googleId);
    } catch (error) {
      debugPrint('Google ID lookup unavailable: ${error.runtimeType}');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetch(double lat, double lon) async {
    try {
      return await NativeGooglePlacesService().details(name: widget.name,
        latitude: lat, longitude: lon, address: widget.address, deferPhoto: true);
    } catch (error) {
      debugPrint('Google place details unavailable: ${error.runtimeType}');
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
        oldWidget.active != widget.active ||
        oldWidget.googlePlaceId != widget.googlePlaceId) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _details, _photoDetails);
}

/// A fixed-size thumbnail. Credits are rendered in a full-width footer.
class LivePlacePreview extends StatelessWidget {
  const LivePlacePreview({super.key, required this.details, required this.fallbackUrl,
    this.fallbackImage, this.width = 100, this.height = 92});
  final Future<Map<String, dynamic>?>? details;
  final String fallbackUrl;
  final Future<String?> Function()? fallbackImage;
  final double width, height;

  Widget _placeholder(bool loading) => ColoredBox(
    color: const Color(0xFFE4F1F4),
    child: Center(child: loading
      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF087E8B)))
      : const Icon(Icons.place_outlined, size: 30, color: Color(0xFF087E8B))),
  );

  Widget _fallback() {
    if (fallbackUrl.isNotEmpty) {
      return Image.network(fallbackUrl, fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(false));
    }
    return FutureBuilder<String?>(future: fallbackImage?.call(), builder: (context, snapshot) {
      final url = snapshot.data ?? '';
      if (url.isEmpty) return _placeholder(snapshot.connectionState == ConnectionState.waiting);
      return Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => _placeholder(false));
    });
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: SizedBox(width: width, height: height,
      child: FutureBuilder<Map<String, dynamic>?>(future: details, builder: (context, snapshot) {
        final url = snapshot.data?['photoUrl']?.toString() ?? '';
        return url.startsWith('https://')
            ? Image.network(url, fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallback())
            : _fallback();
      }),
    ),
  );
}

class LivePlaceRating extends StatelessWidget {
  const LivePlaceRating({super.key, required this.details});
  final Future<Map<String, dynamic>?>? details;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: details, builder: (context, snapshot) {
      final data = snapshot.data;
      final rating = data?['rating'] as num?;
      if (rating == null) return const SizedBox.shrink();
      final count = data?['ratingCount'];
      return Padding(padding: const EdgeInsets.only(top: 3),
        child: Text('★ ${rating.toStringAsFixed(1)}${count == null ? '' : ' ($count)'}',
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF087E8B))));
    },
  );
}

/// Keep all required source and author credits visible, using the card width
/// instead of forcing names into a narrow thumbnail column.
class LivePlaceCredits extends StatelessWidget {
  const LivePlaceCredits({super.key, required this.details, this.photoDetails});
  final Future<Map<String, dynamic>?>? details;
  final Future<Map<String, dynamic>?>? photoDetails;
  static const _style = TextStyle(fontSize: 12, color: Color(0xFF526570));

  Future<void> _open(String? url) async {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try { await launchUrl(uri, mode: LaunchMode.externalApplication); } catch (_) {}
  }

  Widget _credit(String name, [String? url]) => InkWell(
    onTap: url == null || url.isEmpty ? null : () => _open(url),
    child: Text(name, style: _style.copyWith(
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

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: details, builder: (context, snapshot) {
      final base = snapshot.data;
      if (base == null) return const SizedBox.shrink();
      return FutureBuilder<Map<String, dynamic>?>(
        future: photoDetails,
        builder: (context, photoSnapshot) => _buildCredits(photoSnapshot.data ?? base),
      );
    },
  );

  Widget _buildCredits(Map<String, dynamic> data) {
      final hasPhoto = (data['photoUrl']?.toString() ?? '').startsWith('https://');
      return Padding(padding: const EdgeInsets.only(top: 5),
        child: Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _credit('Google Maps', data['mapsUrl']?.toString()),
            if (hasPhoto) ...[
              ..._credits(data['photoCredit']),
              for (final author in (data['authors'] as List? ?? []))
                if (author is Map) _credit(author['name']?.toString() ?? 'Photo contributor',
                  author['url']?.toString()),
            ],
            for (final credit in (data['credits'] as List? ?? [])) ..._credits(credit),
          ]));
  }
}
