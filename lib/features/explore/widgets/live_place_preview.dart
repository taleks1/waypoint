import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/native_google_places_service.dart';
import '../services/wikimedia_photo_service.dart';

/// Live display only: Google details are never copied to saved trip models.
class LivePlaceData extends StatefulWidget {
  const LivePlaceData({super.key, required this.name, required this.latitude,
    required this.longitude, required this.address, required this.builder,
    this.active = true, this.googlePlaceId, this.category = ''});
  final String name, address, category;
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
  static final _lastFailureLog = <String, DateTime>{};

  // Log only safe native error codes; avoid flooding logcat for every card.
  static void _logPlacesFailure(Object error) {
    final code = error is PlatformException ? error.code : error.runtimeType.toString();
    final status = error is PlatformException && error.details is int
        ? ' status=${error.details}' : '';
    final key = '$code$status';
    final now = DateTime.now();
    final previous = _lastFailureLog[key];
    if (previous != null && now.difference(previous) < const Duration(seconds: 30)) {
      return;
    }
    _lastFailureLog[key] = now;
    debugPrint('Google Places unavailable: code=$code$status');
  }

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
    final name = widget.name;
    final useWiki = WikimediaPhotoService.eligibleCategory(widget.category);
    _photoDetails = _details!.then((data) async {
      final token = data?['photoToken']?.toString() ?? '';
      if (token.isNotEmpty) {
        final photo = await NativeGooglePlacesService().detailPhoto(token);
        if ((photo?['photoUrl']?.toString() ?? '').startsWith('https://')) {
          return <String, dynamic>{...?data, ...?photo};
        }
      }
      if (useWiki && lat != null && lon != null) {
        final wiki = await WikimediaPhotoService.photo(name: name,
          latitude: lat, longitude: lon);
        if (wiki != null) {
          return <String, dynamic>{...?data, ...wiki};
        }
      }
      return data;
    });
  }

  Future<Map<String, dynamic>?> _fetchById(String googleId) async {
    try {
      return await NativeGooglePlacesService().detailsById(googleId);
    } catch (error) {
      _logPlacesFailure(error);
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetch(double lat, double lon) async {
    try {
      return await NativeGooglePlacesService().details(name: widget.name,
        latitude: lat, longitude: lon, address: widget.address, deferPhoto: true);
    } catch (error) {
      _logPlacesFailure(error);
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
        oldWidget.active != widget.active || oldWidget.category != widget.category ||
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
      return Image.network(fallbackUrl, headers: WikimediaPhotoService.imageHeaders(fallbackUrl), fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(false));
    }
    return FutureBuilder<String?>(future: fallbackImage?.call(), builder: (context, snapshot) {
      final url = snapshot.data ?? '';
      if (url.isEmpty) return _placeholder(snapshot.connectionState == ConnectionState.waiting);
      return Image.network(url, headers: WikimediaPhotoService.imageHeaders(url), fit: BoxFit.cover, errorBuilder: (_, _, _) => _placeholder(false));
    });
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: SizedBox(width: width, height: height,
      child: FutureBuilder<Map<String, dynamic>?>(future: details, builder: (context, snapshot) {
        if (details != null && snapshot.connectionState == ConnectionState.waiting) {
          return _placeholder(true);
        }
        final url = snapshot.data?['photoUrl']?.toString() ?? '';
        return url.startsWith('https://')
            ? Image.network(url, headers: WikimediaPhotoService.imageHeaders(url), fit: BoxFit.cover,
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

/// A compact, readable attribution strip. Keep distinct source links and
/// complete author names; collapse only genuinely duplicate labels.
class GoogleCreditStrip extends StatelessWidget {
  const GoogleCreditStrip({super.key, required this.data,
    this.includeGoogle = true, this.includePhoto = true,
    this.includePlaceCredits = true, this.overlay = false});
  final Map<String, dynamic> data;
  final bool includeGoogle, includePhoto, includePlaceCredits, overlay;

  static const style = TextStyle(fontSize: 12, color: Color(0xFF5E5E5E),
    fontWeight: FontWeight.w400, fontStyle: FontStyle.normal,
    letterSpacing: 0, height: 1.25);

  static List<({String name, String url})> entries(
    Map<String, dynamic> data, {
    bool includeGoogle = true, bool includePhoto = true,
    bool includePlaceCredits = true,
  }) {
    final items = <({String name, String url})>[];
    void add(Object? name, Object? url) {
      final label = name?.toString().trim() ?? '';
      final link = url?.toString().trim() ?? '';
      if (label.isEmpty) return;
      if (items.any((item) => item.name == label &&
          (item.url == link || link.isEmpty))) {
        return;
      }
      if (link.isNotEmpty) {
        items.removeWhere((item) => item.name == label && item.url.isEmpty);
      }
      items.add((name: label, url: link));
    }
    void addRaw(Object? raw) {
      if (raw is! Map) return;
      final links = (raw['links'] as List? ?? []).whereType<Map>();
      for (final link in links) {
        add(link['name'], link['url']);
      }
      add(raw['text'], raw['url']);
      add(raw['name'], raw['url']);
    }
    if (includeGoogle) add('Google Maps', data['mapsUrl']);
    if (includePhoto && (data['photoUrl']?.toString() ?? '').startsWith('https://')) {
      addRaw(data['photoCredit']);
      for (final author in (data['authors'] as List? ?? [])) {
        addRaw(author);
      }
    }
    if (includePlaceCredits) {
      for (final credit in (data['credits'] as List? ?? [])) {
        addRaw(credit);
      }
    }
    return items;
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Leave the content visible if a source cannot be opened.
    }
  }

  @override
  Widget build(BuildContext context) {
    final compactCommons = includePhoto &&
      data['photoSource'] == 'wikimedia' &&
      (data['photoUrl']?.toString() ?? '').startsWith('https://');
    final credits = entries(data, includeGoogle: includeGoogle,
      includePhoto: includePhoto && !compactCommons,
      includePlaceCredits: includePlaceCredits);
    final photoCredits = compactCommons
        ? entries(data, includeGoogle: false, includePlaceCredits: false)
        : <({String name, String url})>[];
    if (credits.isEmpty && photoCredits.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: overlay ? Colors.transparent : const Color(0xFFF8FAFB),
        borderRadius: overlay ? BorderRadius.zero : null,
      ),
      child: Padding(
        padding: overlay
          ? const EdgeInsets.symmetric(horizontal: 3, vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Wrap(spacing: overlay ? 4 : 7,
          runSpacing: overlay ? 1 : 3, children: [
          if (photoCredits.isNotEmpty)
            InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Photo credits'),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final credit in photoCredits)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: InkWell(
                              onTap: credit.url.startsWith('https://')
                                  ? () => _open(credit.url) : null,
                              child: Text(credit.name,
                                style: style.copyWith(
                                  decoration: credit.url.startsWith('https://')
                                      ? TextDecoration.underline : null)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Close')),
                  ],
                ),
              ),
              child: const Tooltip(
                message: 'Photo credits',
                child: Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.info_outline, size: 13,
                    color: Color(0xFF5E5E5E)),
                ),
              ),
            ),
          for (final credit in credits)
            InkWell(
              onTap: credit.url.startsWith('https://')
                  ? () => _open(credit.url) : null,
              child: Text(credit.name,
                softWrap: credit.name != 'Google Maps',
                style: (overlay
                  ? style.copyWith(fontSize: 9.5, color: Colors.white,
                       shadows: const [Shadow(color: Colors.black87,
                         blurRadius: 3, offset: Offset(0, 1))])
                  : style).copyWith(
                  decoration: credit.name != 'Google Maps' &&
                    credit.url.startsWith('https://')
                    ? TextDecoration.underline : TextDecoration.none)),
            ),
        ]),
      ),
    );
  }
}

/// Small attribution on the *photo*, not another row beside the itinerary
/// title. Tapping it reveals all actual provider/photo attributions.
class LivePlaceCompactCredit extends StatelessWidget {
  const LivePlaceCompactCredit({
    super.key, required this.details, required this.photoDetails,
  });

  final Future<Map<String, dynamic>?>? details;
  final Future<Map<String, dynamic>?>? photoDetails;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: details,
    builder: (context, detailSnapshot) => FutureBuilder<Map<String, dynamic>?>(
      future: photoDetails,
      builder: (context, photoSnapshot) {
        final base = detailSnapshot.data;
        final photo = photoSnapshot.data;
        if (base == null && photo == null) return const SizedBox.shrink();
        final data = <String, dynamic>{...?base, ...?photo};
        final fullCredits = GoogleCreditStrip.entries(
          data, includeGoogle: base != null);
        if (fullCredits.isEmpty) return const SizedBox.shrink();
        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(3),
          child: InkWell(
            borderRadius: BorderRadius.circular(3),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (_) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Photo and place credits',
                        style: TextStyle(fontSize: 16,
                          fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      GoogleCreditStrip(data: data,
                        includeGoogle: base != null),
                    ],
                  ),
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 2, vertical: 1),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 62),
                child: Text(base != null ? 'Google Maps' : 'ⓘ',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9,
                    height: 1.15, fontWeight: FontWeight.w600,
                    color: Colors.white,
                    shadows: [Shadow(color: Colors.black87,
                      blurRadius: 3, offset: Offset(0, 1))])),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Live data credit footer, shared by itinerary, saved places and AI previews.
class LivePlaceCredits extends StatelessWidget {
  const LivePlaceCredits({super.key, required this.details, this.photoDetails});
  final Future<Map<String, dynamic>?>? details;
  final Future<Map<String, dynamic>?>? photoDetails;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: details,
    builder: (context, snapshot) {
      final base = snapshot.data;
      return FutureBuilder<Map<String, dynamic>?>(
        future: photoDetails,
        builder: (context, photoSnapshot) {
          final photo = photoSnapshot.data;
          if (base == null && photo == null) return const SizedBox.shrink();
          return GoogleCreditStrip(data: {...?base, ...?photo},
            includeGoogle: base != null);
        },
      );
    },
  );
}
