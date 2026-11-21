import 'package:flutter/material.dart';
import '../../../shared/widgets/waypoint_design.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../explore/services/explore_place_service.dart';
import '../../explore/screens/explore_screen.dart';
import '../../explore/widgets/live_place_preview.dart';
import '../models/saved_place.dart';
import '../services/saved_place_service.dart';
import '../widgets/saved_heart_style.dart';

class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const canvas = Color(0xFFF8FAFB);
  static const line = Color(0xFFDCE8ED);

  final _service = SavedPlaceService();
  final _placeService = ExplorePlaceService();
  final Map<String, Future<String?>> _images = {};
  final _searchController = TextEditingController();
  final _liveLabels = <String, String>{};
  late final Stream<List<SavedPlace>> _savedStream;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _savedStream = _service.getSavedPlaces();
  }

  void _recordLiveLabel(String id, Map<String, dynamic>? data) {
    if (data == null) {
      return;
    }
    final label = [
      data['name']?.toString() ?? '',
      data['address']?.toString() ?? '',
    ].join(' ');
    if (_liveLabels[id] == label) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _liveLabels[id] == label) {
        return;
      }
      setState(() => _liveLabels[id] = label);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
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
    return _images.putIfAbsent(
      place.id,
      () => _placeService.getPlaceImage(place.id),
    );
  }

  Future<void> _openInGoogle(SavedPlace place) async {
    final preciseLocation = place.address.trim().isNotEmpty
        ? place.address
        : place.locationLabel;
    final query = [
      place.name,
      if (preciseLocation != 'Location not available') preciseLocation,
    ].where((part) => part.trim().isNotEmpty).join(', ');
    final location = query.trim().isNotEmpty
        ? query
        : place.latitude != null && place.longitude != null
        ? '${place.latitude},${place.longitude}'
        : place.name;
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': place.googlePlaceId?.isNotEmpty == true
          ? 'Google Maps place'
          : location,
      if (place.googlePlaceId?.isNotEmpty == true)
        'query_place_id': place.googlePlaceId!,
    });
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication) &&
          mounted) {
        _showError('Could not open Google Maps.');
      }
    } catch (_) {
      if (mounted) _showError('Could not open Google Maps.');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(waypointNotice(message, kind: WaypointNoticeKind.error));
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
    category: place.description.split(' • ').first,
    builder: (context, googleDetails, googlePhoto) =>
        FutureBuilder<Map<String, dynamic>?>(
          future: googleDetails,
          builder: (context, snapshot) {
            final live = snapshot.data;
            _recordLiveLabel(place.id, live);
            final liveName = live?['name']?.toString().trim() ?? '';
            final liveAddress = live?['address']?.toString().trim() ?? '';
            final title = liveName.isEmpty ? place.name : liveName;
            final location =
                place.city.trim().isNotEmpty && place.country.trim().isNotEmpty
                ? place.locationLabel
                : liveAddress.isNotEmpty
                ? liveAddress
                              .split(',')
                              .map((part) => part.trim())
                              .where((part) => part.isNotEmpty)
                              .toList()
                              .length >=
                          2
                      ? liveAddress
                            .split(',')
                            .map((part) => part.trim())
                            .where((part) => part.isNotEmpty)
                            .toList()
                            .reversed
                            .take(2)
                            .toList()
                            .reversed
                            .join(', ')
                      : liveAddress
                : place.locationLabel;
            return Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: ValueKey('saved-place-${place.id}'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => _openInGoogle(place),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Stack(
                            children: [
                              LivePlacePreview(
                                details: googlePhoto,
                                fallbackUrl: place.imageUrl,
                                fallbackImage: () => _image(place),
                                width: 72,
                                height: 72,
                              ),
                              Positioned(
                                bottom: 0, right: 0,
                                child: LivePlaceCompactCredit(
                                  details: googleDetails,
                                  photoDetails: googlePhoto,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: darkTeal,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_outlined,
                                      color: muted,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        location,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove from Saved',
                            onPressed: () => _remove(place),
                            icon: const Icon(
                              Icons.favorite_rounded,
                              size: 21,
                              color: SavedHeartStyle.color,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),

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
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 17, 20, 2),
            child: Text(
              'Saved Places',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: darkTeal,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'Your favorite places, ready to explore.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 13),
            child: TextField(
              key: const ValueKey('saved-places-search'),
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: const Icon(Icons.search_rounded, color: teal),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear saved search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 12,
                ),
                filled: false,
                fillColor: Colors.white,
                border: UnderlineInputBorder(
                  borderSide: const BorderSide(color: line),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: const BorderSide(color: line),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: const BorderSide(color: teal, width: 1.5),
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<SavedPlace>>(
              stream: _savedStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load saved places.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: teal),
                  );
                }
                final places = snapshot.data!;
                if (places.isEmpty) {
                  return SingleChildScrollView(
                    child: WaypointEmptyState(
                      icon: Icons.favorite_border_rounded,
                      tint: WaypointDesign.pink,
                      accent: const Color(0xFFAD4269),
                      title: 'No saved places yet',
                      description: 'Save places from Explore to find them here.',
                      actionLabel: 'Explore places',
                      onAction: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(builder: (_) => const Scaffold(
                          body: SafeArea(child: ExploreScreen()),
                        )),
                      ),
                    ),
                  );
                }
                final visible = places.where((place) {
                  final known = _liveLabels[place.id];
                  if (known == null &&
                      _query.trim().isNotEmpty &&
                      place.googlePlaceId?.isNotEmpty == true) {
                    return true;
                  }
                  return place.matchesQuery(_query, liveName: known ?? '');
                }).toList();
                if (visible.isEmpty) {
                  return SingleChildScrollView(
                    child: WaypointEmptyState(
                      icon: Icons.search_rounded,
                      title: 'No saved places match your search.',
                      description: 'Try a different name or clear your search.',
                      actionLabel: 'Clear search',
                      onAction: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 25),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 7),
                  itemBuilder: (context, index) => _savedCard(visible[index]),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
