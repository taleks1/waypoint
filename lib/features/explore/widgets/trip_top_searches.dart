import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../trips/models/trip.dart';
import '../models/explore_place.dart';
import '../services/explore_place_service.dart';
import '../services/google_top_places_service.dart';

class TripTopSearches extends StatefulWidget {
  const TripTopSearches({
    super.key,
    required this.trip,
    required this.nearbyPlaces,
    required this.placeService,
  });

  final Trip trip;
  final List<ExplorePlace> nearbyPlaces;
  final ExplorePlaceService placeService;

  @override
  State<TripTopSearches> createState() => _TripTopSearchesState();
}

class _TripTopSearchesState extends State<TripTopSearches> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const muted = Color(0xFF657575);
  static const choices = [
    ('attractions', 'Best attractions', Icons.account_balance_outlined),
    ('restaurants', 'Best restaurants', Icons.restaurant_rounded),
    ('cafes', 'Best cafes', Icons.coffee_rounded),
    ('museums', 'Museums', Icons.museum_outlined),
  ];

  String _selected = 'attractions';
  List<GoogleTopPlace>? _googlePlaces;
  bool _loading = false;
  String? _error;
  int _request = 0;

  Future<void> _open(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the website.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the website.')),
        );
      }
    }
  }

  Uri _mapsSearch(String query) => Uri.https(
    'www.google.com',
    '/maps/search/',
    {'api': '1', 'query': query},
  );

  Future<void> _search(String category, String label) async {
    if (!GoogleTopPlacesService.isConfigured) {
      await _open(_mapsSearch('$label in ${widget.trip.destination}'));
      return;
    }

    final request = ++_request;
    setState(() {
      _selected = category;
      _googlePlaces = null;
      _loading = true;
      _error = null;
    });
    try {
      final places = await GoogleTopPlacesService().search(
        tripId: widget.trip.id,
        category: category,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _googlePlaces = places;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = 'Google places are temporarily unavailable.';
        _loading = false;
      });
    }
  }

  Widget _nearbyCard(ExplorePlace place) {
    return SizedBox(
      width: 180,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(_mapsSearch('${place.name}, ${place.address}')),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 105,
                width: double.infinity,
                child: FutureBuilder<String?>(
                  future: place.imageUrl.isNotEmpty
                      ? Future.value(place.imageUrl)
                      : widget.placeService.getPlaceImage(place.id),
                  builder: (context, snapshot) {
                    final url = snapshot.data;
                    if (url == null || url.isEmpty) {
                      return const ColoredBox(
                        color: Color(0xFFEAF2EF),
                        child: Icon(Icons.place_outlined, color: teal, size: 34),
                      );
                    }
                    return Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: Color(0xFFEAF2EF),
                        child: Icon(Icons.place_outlined, color: teal, size: 34),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(place.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800,
                            color: darkTeal, fontSize: 14)),
                    const SizedBox(height: 5),
                    Text(place.category, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _googleCard(GoogleTopPlace place) {
    final choice = choices.firstWhere((item) => item.$1 == _selected);
    return SizedBox(
      width: 210,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            final uri = Uri.tryParse(place.mapsUrl);
            _open(uri != null && uri.scheme == 'https'
                ? uri
                : _mapsSearch('${place.name}, ${widget.trip.destination}'));
          },
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFFEAF2EF),
                  child: Icon(choice.$3, color: teal),
                ),
                const SizedBox(height: 8),
                Text(place.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: darkTeal,
                        fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 5),
                if (place.rating != null)
                  Row(children: [
                    const Icon(Icons.star_rounded, color: Color(0xFFC99A45), size: 17),
                    const SizedBox(width: 4),
                    Expanded(child: Text(
                      '${place.rating!.toStringAsFixed(1)}'
                      '${place.ratingCount == null ? '' : ' (${place.ratingCount})'}',
                      style: const TextStyle(color: darkTeal, fontSize: 12),
                    )),
                  ]),
                const SizedBox(height: 5),
                Text(place.address, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 11)),
                const Spacer(),
                const Text('Google Maps', style: TextStyle(
                    color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final google = _googlePlaces;
    final nearby = widget.nearbyPlaces.take(8).toList();
    final configured = GoogleTopPlacesService.isConfigured;
    final attributions = <String, String>{
      for (final place in google ?? <GoogleTopPlace>[])
        for (final item in place.attributions) item.name: item.url,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text('Top searches', style: TextStyle(
            color: darkTeal, fontSize: 20, fontWeight: FontWeight.w800,
          )),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: choices.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final choice = choices[index];
              return ActionChip(
                avatar: Icon(choice.$3, size: 17, color: teal),
                backgroundColor: Colors.white,
                label: Text(choice.$2),
                onPressed: () => _search(choice.$1, choice.$2),
              );
            },
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(25),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (google != null) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: Text('Results from Google Maps', style: TextStyle(
              color: muted, fontSize: 12,
            )),
          ),
          if (google.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No Google places found.'),
            )
          else
            SizedBox(
              height: 222,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: google.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _googleCard(google[index]),
              ),
            ),
          for (final entry in attributions.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextButton(
                onPressed: entry.value.startsWith('https://')
                    ? () => _open(Uri.parse(entry.value))
                    : null,
                child: Text(entry.key),
              ),
            ),
        ] else ...[
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 5),
              child: Text(_error!, style: const TextStyle(color: muted)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: Text(
              configured
                  ? 'Choose a search above for live Google results.'
                  : 'Search Google Maps above, or discover nearby places below (Geoapify / OpenStreetMap).',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ),
          if (nearby.isNotEmpty)
            SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: nearby.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _nearbyCard(nearby[index]),
              ),
            ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}
