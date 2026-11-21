import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/native_google_places_service.dart';
import '../services/wikimedia_photo_service.dart';
import 'live_place_preview.dart';

const _teal = Color(0xFF087E8B);
const _dark = Color(0xFF16425B);

Future<void> showGooglePlaceDetails(BuildContext context, {
  required String name, required double latitude, required double longitude,
  String address = '',
  Future<Map<String, dynamic>?>? loadedDetails,
  String? googleId,
}) => showModalBottomSheet<void>(
  context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
  backgroundColor: Colors.white,
  builder: (_) => _GooglePlaceDetails(name: name, latitude: latitude, longitude: longitude, address: address,
    loadedDetails: loadedDetails, googleId: googleId),
);

class _GooglePlaceDetails extends StatefulWidget {
  const _GooglePlaceDetails({required this.name, required this.latitude,
    required this.longitude, required this.address, this.loadedDetails, this.googleId});
  final String name, address;
  final double latitude, longitude;
  final Future<Map<String, dynamic>?>? loadedDetails;
  final String? googleId;

  @override
  State<_GooglePlaceDetails> createState() => _GooglePlaceDetailsState();
}

class _GooglePlaceDetailsState extends State<_GooglePlaceDetails> {
  late final Future<Map<String, dynamic>?> _details;

  @override
  void initState() {
    super.initState();
    _details = widget.loadedDetails ??
      (widget.googleId?.isNotEmpty == true
        ? NativeGooglePlacesService().detailsById(
            widget.googleId!, deferPhoto: false)
        : NativeGooglePlacesService().details(
            name: widget.name, latitude: widget.latitude,
            longitude: widget.longitude, address: widget.address));
  }

  Future<void> _open(String? url) async {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // External app may not be available.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open link.')));
    }
  }

  String get _fallback => Uri.https('www.google.com', '/maps/search/', {
    'api': '1', 'query': widget.googleId != null ? widget.name : '${widget.latitude},${widget.longitude}',
    if (widget.googleId != null) 'query_place_id': widget.googleId!,
  }).toString();

  @override
  Widget build(BuildContext context) => SafeArea(top: false, child: FractionallySizedBox(
    heightFactor: .85,
    child: FutureBuilder<Map<String, dynamic>?>(
      future: _details,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final photo = data?['photoUrl'] as String?;
        final hours = (data?['hours'] as List? ?? []).whereType<String>();
        final rating = data?['rating'] as num?;
        final status = data?['status'] as String?;
        return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          Text(data?['name']?.toString() ?? widget.name,
            style: const TextStyle(color: _dark, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (loading) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
          if (!loading && data == null)
            Text(snapshot.hasError
                ? 'Google details are unavailable or the daily quota has been reached. Your original place remains available.'
                : 'No confidently matching Google place was found. Your original place remains available.'),
          if (data != null) ...[
            if (photo != null && photo.startsWith('https://')) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: Stack(fit: StackFit.expand, children: [
                    Image.network(photo,
                      headers: WikimediaPhotoService.imageHeaders(photo),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink()),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: GoogleCreditStrip(data: data, overlay: true),
                    ),
                  ]),
                ),
              ),
            ] else
              GoogleCreditStrip(data: data),
            const SizedBox(height: 6),
            if (rating != null) Row(children: [
              const Icon(Icons.star_rounded, color: Colors.amber),
              const SizedBox(width: 5),
              Text('${rating.toStringAsFixed(1)} · ${data['ratingCount'] ?? '—'} ratings',
                style: const TextStyle(color: _dark, fontWeight: FontWeight.w700)),
            ]),
            if (data['address'] != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(data['address'].toString())),
            if (status == 'CLOSED_PERMANENTLY' || status == 'CLOSED_TEMPORARILY')
              Text(status == 'CLOSED_PERMANENTLY' ? 'Permanently closed' : 'Temporarily closed'),
            if (hours.isNotEmpty) ...[
              const Divider(),
              const Text('Regular opening hours', style: TextStyle(color: _dark, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final hour in hours) Padding(padding: const EdgeInsets.only(bottom: 5), child: Text(hour)),
              const Text('Holiday or special hours may differ.', style: TextStyle(fontSize: 12)),
            ],
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => _open(data?['mapsUrl']?.toString() ?? _fallback),
            icon: const Icon(Icons.open_in_new, color: _teal), label: const Text('Open in Google Maps')),
        ]);
      },
    ),
  ));
}
