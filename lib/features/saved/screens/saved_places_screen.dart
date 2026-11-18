import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../explore/services/explore_place_service.dart';
import '../../explore/widgets/live_place_preview.dart';
import '../models/saved_place.dart';
import '../services/saved_place_service.dart';

class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const canvas = Color(0xFFF0F7FA);
  static const line = Color(0xFFDCE8ED);

  final _service = SavedPlaceService();
  final _placeService = ExplorePlaceService();
  final Map<String, Future<String?>> _images = {};

  @override
  void dispose() {
    _placeService.dispose();
    _images.clear();
    super.dispose();
  }

  Future<String?> _image(SavedPlace place) {
    if (place.googlePlaceId?.isNotEmpty == true &&
        !place.imageUrl.startsWith('https://')) {
      return Future.value(null);
    }
    if (place.imageUrl.startsWith('https://')) {
      return Future.value(place.imageUrl);
    }
    if (place.id.isEmpty) {
      return Future.value(null);
    }
    return _images.putIfAbsent(place.id, () => _placeService.getPlaceImage(place.id));
  }

  Future<void> _openInGoogle(SavedPlace place) async {
    final preciseLocation = place.address.trim().isNotEmpty
        ? place.address : place.locationLabel;
    final query = [
      place.name,
      if (preciseLocation != 'Location not available') preciseLocation,
    ].where((part) => part.trim().isNotEmpty).join(', ');
    final location = query.trim().isNotEmpty ? query
        : place.latitude != null && place.longitude != null
          ? '${place.latitude},${place.longitude}' : place.name;
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': place.googlePlaceId?.isNotEmpty == true
        ? 'Google Maps place' : location,
      if (place.googlePlaceId?.isNotEmpty == true)
        'query_place_id': place.googlePlaceId!,
    });
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication) && mounted) {
        _showError('Could not open Google Maps.');
      }
    } catch (_) {
      if (mounted) _showError('Could not open Google Maps.');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _remove(SavedPlace place) async {
    try {
      await _service.removePlace(place.id);
      _images.remove(place.id);
    } catch (_) {
      if (mounted) _showError('Could not remove the place.');
    }
  }

  Widget _savedCard(SavedPlace place) => LivePlaceData(
    key: ValueKey('live-saved-${place.id}'),
    name: place.name,
    latitude: place.latitude,
    longitude: place.longitude,
    address: place.address,
    googlePlaceId: place.googlePlaceId,
    builder: (context, googleDetails, googlePhoto) =>
      FutureBuilder<Map<String, dynamic>?>(
        future: googleDetails,
        builder: (context, snapshot) {
          final live = snapshot.data;
          final liveName = live?['name']?.toString().trim() ?? '';
          final liveAddress = live?['address']?.toString().trim() ?? '';
          final title = liveName.isEmpty ? place.name : liveName;
          final location = liveAddress.isEmpty
            ? place.locationLabel : liveAddress;
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: ValueKey('saved-place-${place.id}'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openInGoogle(place),
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: line)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      LivePlacePreview(
                        details: googlePhoto,
                        fallbackUrl: place.imageUrl,
                        fallbackImage: () => _image(place),
                        width: 78, height: 78,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: darkTeal,
                              fontSize: 14, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Row(children: [
                            const Icon(Icons.location_on_outlined,
                              color: muted, size: 14),
                            const SizedBox(width: 3),
                            Expanded(child: Text(location, maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: muted,
                                fontSize: 11))),
                          ]),
                          const SizedBox(height: 5),
                          const Text('Open in Google Maps',
                            style: TextStyle(color: teal, fontSize: 11,
                              fontWeight: FontWeight.w700)),
                        ],
                      )),
                      IconButton(
                        tooltip: 'Remove saved place',
                        onPressed: () => _remove(place),
                        icon: const Icon(Icons.bookmark_remove_outlined,
                          size: 21, color: muted),
                        visualDensity: VisualDensity.compact,
                      ),
                    ]),
                    LivePlaceCredits(
                      details: googleDetails, photoDetails: googlePhoto),
                  ],
                ),
              ),
            ),
          );
        },
      ),
  );

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: canvas,
    child: SafeArea(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 17, 20, 2),
          child: Text('Saved Places', style: TextStyle(
            fontSize: 24, fontWeight: FontWeight.w800, color: darkTeal)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Text('Your favorite places, ready to explore.',
            style: TextStyle(fontSize: 12, color: muted)),
        ),
        Expanded(child: StreamBuilder<List<SavedPlace>>(
          stream: _service.getSavedPlaces(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Could not load saved places.'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator(color: teal));
            }
            final places = snapshot.data!;
            if (places.isEmpty) {
              return const Center(child: Column(
                mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.bookmark_border_rounded, size: 45, color: teal),
                  SizedBox(height: 10),
                  Text('No saved places yet', style: TextStyle(
                    color: darkTeal, fontSize: 17, fontWeight: FontWeight.w800)),
                  SizedBox(height: 6),
                  Text('Save places from Explore to find them here.',
                    style: TextStyle(color: muted, fontSize: 12)),
                ],
              ));
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 25),
              itemCount: places.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) => _savedCard(places[index]),
            );
          },
        )),
      ],
    )),
  );
}
