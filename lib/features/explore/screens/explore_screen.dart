import 'package:flutter/material.dart';

import '../../saved/models/saved_place.dart';
import '../../saved/services/saved_place_service.dart';
import '../../trips/models/trip.dart';
import '../../trips/services/destination_search_service.dart';
import '../models/explore_place.dart';
import '../services/explore_place_service.dart';
import '../widgets/add_place_to_trip_button.dart';

class ExploreScreen extends StatefulWidget {
  final Trip? trip;
  final String? initialSearch;

  const ExploreScreen({super.key, this.trip, this.initialSearch});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);
  static const Color gold = Color(0xFFC99A45);

  final ExplorePlaceService _placeService = ExplorePlaceService();
  final DestinationSearchService _destinationService =
      DestinationSearchService();
  final SavedPlaceService _savedService = SavedPlaceService();

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  ExplorePlaceCategory _selectedCategory = ExplorePlaceCategory.attractions;

  AttractionFilter _selectedAttractionFilter = AttractionFilter.all;

  List<ExplorePlace> _places = [];
  List<Destination> _suggestions = [];

  Destination? _selectedDestination;

  bool _isLoading = false;
  bool _isSearching = false;
  String? _error;

  Widget _buildPlaceImage(ExplorePlace place) {
    return FutureBuilder<String?>(
      future: _placeService.getPlaceImage(place.id),
      builder: (context, snapshot) {
        final imageUrl = snapshot.data;

        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: 82,
            width: 82,
            decoration: BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Center(
              child: SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: teal),
              ),
            ),
          );
        }

        if (imageUrl == null || imageUrl.isEmpty) {
          return Container(
            height: 82,
            width: 82,
            decoration: BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(_getPlaceIcon(place.category), color: teal, size: 30),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Image.network(
            imageUrl,
            height: 82,
            width: 82,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                height: 82,
                width: 82,
                color: cream,
                child: Icon(
                  _getPlaceIcon(place.category),
                  color: teal,
                  size: 30,
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildAttractionFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: SizedBox(
        height: 45,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: AttractionFilter.values.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final filter = AttractionFilter.values[index];

            final isSelected = _selectedAttractionFilter == filter;

            return GestureDetector(
              onTap: () => _changeAttractionFilter(filter),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF176873) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF176873)
                        : const Color(0xFFD5E2E0),
                  ),
                ),
                child: Text(
                  filter.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF123F46),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    final trip = widget.trip;

    if (trip != null) {
      final city = trip.city ?? trip.destination;
      _searchController.text = city;

      if (trip.latitude != null && trip.longitude != null) {
        final destination = Destination(
          id: trip.geocodingId,
          city: city,
          country: trip.country ?? '',
          countryCode: trip.countryCode ?? '',
          latitude: trip.latitude!,
          longitude: trip.longitude!,
        );

        _selectedDestination = destination;

        _loadPlaces(
          latitude: destination.latitude,
          longitude: destination.longitude,
        );
      } else {
        _resolveInitialDestination(city);
      }
    } else if (widget.initialSearch != null &&
        widget.initialSearch!.trim().isNotEmpty) {
      _searchController.text = widget.initialSearch!;
      _resolveInitialDestination(widget.initialSearch!);
    }
  }

  Future<void> _resolveInitialDestination(String query) async {
    try {
      final results = await _destinationService.search(query);

      if (!mounted) return;

      if (results.isEmpty) {
        setState(() {
          _error = 'Destination not found. Please try another search.';
        });
        return;
      }

      final normalizedQuery = query.trim().toLowerCase();

      final destination = results.firstWhere(
        (result) => result.city.toLowerCase() == normalizedQuery,
        orElse: () => results.first,
      );

      setState(() {
        _selectedDestination = destination;
        _searchController.text = destination.displayName;
      });

      await _loadPlaces(
        latitude: destination.latitude,
        longitude: destination.longitude,
      );
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Could not find this destination. Please try searching again.';
      });
    }
  }

  Future<void> _loadPlaces({
    required double latitude,
    required double longitude,
  }) async {
    setState(() {
      _isLoading = true;
      _error = null;
      _places = [];
    });

    try {
      final results = await _placeService.getPlaces(
        latitude: latitude,
        longitude: longitude,
        category: _selectedCategory,
        attractionFilter: _selectedAttractionFilter,
      );

      if (!mounted) return;

      setState(() {
        _places = results;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = 'Could not load places. Please try again.';
        _isLoading = false;
      });
    }
  }

  Future<void> _searchDestinations(String query) async {
    if (query.trim().length < 2) {
      setState(() {
        _suggestions = [];
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
    });

    try {
      final results = await _destinationService.search(query);

      if (!mounted) return;

      setState(() {
        _suggestions = results;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _suggestions = [];
        _isSearching = false;
      });
    }
  }

  void _selectDestination(Destination destination) {
    FocusScope.of(context).unfocus();

    setState(() {
      _selectedDestination = destination;
      _searchController.text = destination.displayName;
      _suggestions = [];
    });

    _loadPlaces(
      latitude: destination.latitude,
      longitude: destination.longitude,
    );
  }

  Future<void> _changeCategory(ExplorePlaceCategory category) async {
    setState(() {
      _selectedCategory = category;
    });

    if (_selectedDestination != null) {
      _loadPlaces(
        latitude: _selectedDestination!.latitude,
        longitude: _selectedDestination!.longitude,
      );
      return;
    }

    final trip = widget.trip;

    if (trip?.latitude != null && trip?.longitude != null) {
      _loadPlaces(latitude: trip!.latitude!, longitude: trip.longitude!);
    }
  }

  Future<void> _changeAttractionFilter(AttractionFilter filter) async {
    if (_selectedAttractionFilter == filter) {
      return;
    }

    setState(() {
      _selectedAttractionFilter = filter;
    });

    final destination = _selectedDestination;

    if (destination != null) {
      await _loadPlaces(
        latitude: destination.latitude,
        longitude: destination.longitude,
      );
      return;
    }

    final trip = widget.trip;

    if (trip?.latitude != null && trip?.longitude != null) {
      await _loadPlaces(latitude: trip!.latitude!, longitude: trip.longitude!);
    }
  }

  Future<void> _toggleSaved(ExplorePlace place) async {
    try {
      final imageUrl = await _placeService.getPlaceImage(place.id);

      final savedPlace = SavedPlace(
        id: place.id,
        name: place.name,
        country: _selectedDestination?.country ?? widget.trip?.country ?? '',
        imageUrl: imageUrl ?? '',
        description: [
          place.category,
          place.address,
          place.description,
        ].where((value) => value.isNotEmpty).join(' • '),
      );

      await _savedService.toggleSavedPlace(savedPlace);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${place.name} updated in Saved Places.'),
          backgroundColor: darkTeal,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update saved place.')),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _placeService.dispose();
    _destinationService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            _buildSearchField(),
            if (_suggestions.isNotEmpty) _buildSuggestions(),
            _buildCategories(),
            if (_selectedCategory == ExplorePlaceCategory.attractions)
              _buildAttractionFilters(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selectedDestination?.city ??
                          widget.trip?.city ??
                          'Explore places',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: darkTeal,
                      ),
                    ),
                  ),
                  const Text(
                    'Powered by OpenStreetMap',
                    style: TextStyle(fontSize: 10, color: Colors.black45),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildPlaces()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded, color: darkTeal),
          ),
          const SizedBox(width: 5),
          const Expanded(
            child: Text(
              'Explore',
              style: TextStyle(
                color: darkTeal,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            onChanged: _searchDestinations,
            decoration: InputDecoration(
              hintText: 'Search a city...',
              prefixIcon: const Icon(Icons.search_rounded, color: teal),
              suffixIcon: _isSearching
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: teal,
                        ),
                      ),
                    )
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _suggestions = [];
                          _selectedDestination = null;
                          _places = [];
                        });
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(17),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(17),
                borderSide: BorderSide(color: teal.withValues(alpha: 0.10)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(17),
                borderSide: const BorderSide(color: teal),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
          ),
        ],
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: _suggestions.length,
        separatorBuilder: (_, index) =>
            const Divider(height: 1, indent: 15, endIndent: 15),
        itemBuilder: (context, index) {
          final destination = _suggestions[index];

          return ListTile(
            dense: true,
            leading: const Icon(Icons.location_on_outlined, color: teal),
            title: Text(
              destination.city,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: darkTeal,
              ),
            ),
            subtitle: Text(destination.country),
            onTap: () => _selectDestination(destination),
          );
        },
      ),
    );
  }

  Widget _buildCategories() {
    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 0),
        itemCount: ExplorePlaceCategory.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = ExplorePlaceCategory.values[index];

          final selected = _selectedCategory == category;

          return GestureDetector(
            onTap: () => _changeCategory(category),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
              decoration: BoxDecoration(
                color: selected ? teal : Colors.white,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Text(
                category.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : darkTeal,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlaces() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: teal));
    }

    if (_error != null) {
      return _buildMessage(Icons.cloud_off_rounded, _error!, showRetry: true);
    }

    if (_places.isEmpty) {
      return _buildMessage(
        Icons.travel_explore_rounded,
        _selectedDestination == null && widget.trip == null
            ? 'Search for a city to discover places.'
            : 'No places found in this category.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 25),
      itemCount: _places.length,
      separatorBuilder: (_, index) => const SizedBox(height: 13),
      itemBuilder: (context, index) {
        return _buildPlaceCard(_places[index]);
      },
    );
  }

  Widget _buildPlaceCard(ExplorePlace place) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          _buildPlaceImage(place),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: darkTeal,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  place.category,
                  style: const TextStyle(
                    fontSize: 12,
                    color: teal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (place.address.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    place.address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                ],
              ],
            ),
          ),
          AddPlaceToTripButton(place: place, trip: widget.trip),
          StreamBuilder<List<SavedPlace>>(
            stream: _savedService.getSavedPlaces(),
            builder: (context, snapshot) {
              final isSaved =
                  snapshot.data?.any((saved) => saved.id == place.id) ?? false;

              return IconButton(
                tooltip: isSaved ? 'Remove from saved' : 'Save place',
                onPressed: () => _toggleSaved(place),
                icon: Icon(
                  isSaved
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: isSaved ? teal : Colors.black38,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  IconData _getPlaceIcon(String category) {
    final value = category.toLowerCase();

    if (value.contains('nightclub')) {
      return Icons.nightlife_rounded;
    }

    if (value.contains('bar')) {
      return Icons.local_bar_rounded;
    }

    if (value.contains('restaurant')) {
      return Icons.restaurant_rounded;
    }

    if (value.contains('cafe')) {
      return Icons.local_cafe_rounded;
    }

    if (value.contains('museum')) {
      return Icons.museum_rounded;
    }

    if (value.contains('park')) {
      return Icons.park_rounded;
    }

    return Icons.location_city_rounded;
  }

  Widget _buildMessage(
    IconData icon,
    String message, {
    bool showRetry = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: gold),
            const SizedBox(height: 15),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: darkTeal,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            if (showRetry) ...[
              const SizedBox(height: 15),
              ElevatedButton(
                onPressed: () {
                  final destination = _selectedDestination;
                  final trip = widget.trip;

                  if (destination != null) {
                    _loadPlaces(
                      latitude: destination.latitude,
                      longitude: destination.longitude,
                    );
                  } else if (trip?.latitude != null &&
                      trip?.longitude != null) {
                    _loadPlaces(
                      latitude: trip!.latitude!,
                      longitude: trip.longitude!,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: teal,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
