import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../saved/models/saved_place.dart';
import '../../saved/services/saved_place_service.dart';
import '../../trips/models/trip.dart';
import '../../trips/services/destination_search_service.dart';
import '../models/explore_place.dart';
import '../services/explore_place_service.dart';
import '../widgets/add_place_to_trip_button.dart';
import '../widgets/trip_top_searches.dart';
import '../widgets/google_place_details_sheet.dart';

class ExploreScreen extends StatefulWidget {
  final Trip? trip;
  final String? initialSearch;
  final Destination? initialDestination;

  final bool resultsOnly;
  final bool active;
  final ExplorePlaceCategory initialCategory;
  final AttractionFilter initialFilter;
  final List<String>? initialCustomCategories;
  final String? initialCategoryLabel;

  const ExploreScreen({
    super.key,
    this.trip,
    this.initialSearch,
    this.initialDestination,
    this.resultsOnly = false,
    this.active = true,
    this.initialCategory = ExplorePlaceCategory.attractions,
    this.initialFilter = AttractionFilter.all,
    this.initialCustomCategories,
    this.initialCategoryLabel,
  });

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  static const Color teal = Color(0xFF087E8B);
  static const Color darkTeal = Color(0xFF16425B);
  static const Color cream = Color(0xFFF0F7FA);
  static const Color gold = Color(0xFFFFB86B);

  final ExplorePlaceService _placeService = ExplorePlaceService();
  final DestinationSearchService _destinationService =
      DestinationSearchService();
  final SavedPlaceService _savedService = SavedPlaceService();

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final TextEditingController _placeSearchController = TextEditingController();
  String _placeQuery = '';
  List<String>? _customCategories;
  String? _customCategoryLabel;

  ExplorePlaceCategory _selectedCategory = ExplorePlaceCategory.attractions;

  AttractionFilter _selectedAttractionFilter = AttractionFilter.all;

  List<ExplorePlace> _places = [];
  List<Destination> _suggestions = [];

  Destination? _selectedDestination;

  int _placesRequest = 0;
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
                  color: isSelected ? const Color(0xFF087E8B) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF087E8B)
                        : const Color(0xFFD5E5EA),
                  ),
                ),
                child: Text(
                  filter.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF16425B),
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
    _selectedCategory = widget.initialCategory;
    _selectedAttractionFilter = widget.initialFilter;
    _customCategories = widget.initialCustomCategories;
    _customCategoryLabel = widget.initialCategoryLabel;

    final trip = widget.trip;

    final initial = widget.initialDestination;
    if (initial != null) {
      _selectedDestination = initial;
      _searchController.text = initial.displayName;
      _loadPlaces(latitude: initial.latitude, longitude: initial.longitude);
    } else if (trip != null) {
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
    final request = ++_placesRequest;
    final countryCode = _selectedDestination?.countryCode;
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
        overrideCategories: _customCategories,
        displayCategory: _customCategoryLabel,
        strictLocation: (widget.trip?.destinations.length ?? 0) > 1 && countryCode?.isNotEmpty == true,
        expectedCountryCode: countryCode,
      );

      if (!mounted || request != _placesRequest) return;

      setState(() {
        _places = results;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _placesRequest) return;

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
    _placeSearchController.dispose();
    _searchFocus.dispose();
    _placeService.dispose();
    _destinationService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    if (trip != null && !widget.resultsOnly) {
      return ListView(
        key: const PageStorageKey('trip-explore'),
        padding: EdgeInsets.only(
          top: 20,
          bottom: 88 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (trip.destinations.length > 1) _tripCityPicker(trip),
          _buildExploreCategoryGrid(),
          const SizedBox(height: 26),
          TripTopSearches(
            key: ValueKey(_selectedDestination?.displayName),
            trip: trip,
            destinationName: _selectedDestination?.displayName,
            nearbyPlaces: _places,
            placeService: _placeService,
            active: widget.active,
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: cream,
      appBar: widget.resultsOnly
          ? AppBar(
              title: Text(_customCategoryLabel ??
                  _selectedCategory.label),
            )
          : null,
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.resultsOnly) ...[
                    if (widget.trip == null) _buildHeader(),
                    const SizedBox(height: 16),
                    _buildSearchField(),
                    if (_suggestions.isNotEmpty) _buildSuggestions(),
                    const SizedBox(height: 18),
                    _buildExploreCategoryGrid(),
                    const SizedBox(height: 16),
                    _buildTopSearches(),
                  ],
                  if (widget.resultsOnly && (trip?.destinations.length ?? 0) > 1) _tripCityPicker(trip!),
                  if (_selectedCategory == ExplorePlaceCategory.attractions &&
                      _customCategories == null)
                    _buildAttractionFilters(),
                  const SizedBox(height: 12),
                  _buildPlaceSearchField(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Places in ${_selectedDestination?.city ?? widget.trip?.city ?? 'your destination'}',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: darkTeal,
                            ),
                          ),
                        ),
                        const Text(
                          'Geoapify · OSM',
                          style: TextStyle(fontSize: 10, color: Colors.black45),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          body: _buildPlaces(),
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

  Widget _tripCityPicker(Trip trip) {
    final cities = trip.destinations;
    final index = cities.indexWhere((city) => city.displayName == _selectedDestination?.displayName);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Explore a city', style: TextStyle(color: darkTeal, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          key: ValueKey(index),
          initialValue: index < 0 ? 0 : index,
          isExpanded: true,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.location_on_outlined, color: teal),
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none)),
          items: [
            for (var i = 0; i < cities.length; i++)
              DropdownMenuItem(value: i, child: Text(cities[i].displayName,
                overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (value) {
            if (value != null) _selectDestination(cities[value]);
          },
        ),
      ]),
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
              hintText: 'Search city or destination...',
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

  Future<void> _chooseExploreFilter(
    ExplorePlaceCategory category, {
    AttractionFilter filter = AttractionFilter.all,
  }) async {
    final trip = widget.trip;
    if (trip != null && !widget.resultsOnly) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExploreScreen(
            trip: trip,
            initialDestination: _selectedDestination,
            resultsOnly: true,
            initialCategory: category,
            initialFilter: filter,
          ),
        ),
      );
      return;
    }
    setState(() {
      _selectedCategory = category;
      _selectedAttractionFilter = filter;
      _customCategories = null;
      _customCategoryLabel = null;
      _placeQuery = '';
      _placeSearchController.clear();
    });

    final destination = _selectedDestination;
    if (destination != null) {
      await _loadPlaces(
        latitude: destination.latitude,
        longitude: destination.longitude,
      );
    } else if (widget.trip?.latitude != null &&
        widget.trip?.longitude != null) {
      await _loadPlaces(
        latitude: widget.trip!.latitude!,
        longitude: widget.trip!.longitude!,
      );
    }
  }

  Future<void> _chooseDetailedCategory(
    String label,
    List<String> keys,
  ) async {
    final trip = widget.trip;
    if (trip != null && !widget.resultsOnly) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExploreScreen(
            trip: trip,
            initialDestination: _selectedDestination,
            resultsOnly: true,
            initialCustomCategories: keys,
            initialCategoryLabel: label,
          ),
        ),
      );
      return;
    }
    setState(() {
      _selectedCategory = ExplorePlaceCategory.attractions;
      _selectedAttractionFilter = AttractionFilter.all;
      _customCategories = keys;
      _customCategoryLabel = label;
      _placeQuery = '';
      _placeSearchController.clear();
    });

    final destination = _selectedDestination;
    if (destination != null) {
      await _loadPlaces(
        latitude: destination.latitude,
        longitude: destination.longitude,
      );
    } else if (widget.trip?.latitude != null &&
        widget.trip?.longitude != null) {
      await _loadPlaces(
        latitude: widget.trip!.latitude!,
        longitude: widget.trip!.longitude!,
      );
    }
  }

  Future<void> _browseCategories() async {
    const choices = <(String, String, List<String>)>[
      ('🍕', 'Pizza', ['catering.fast_food.pizza',
          'catering.restaurant.pizza']),
      ('🍝', 'Italian restaurants', ['catering.restaurant.italian']),
      ('🥢', 'Japanese restaurants', ['catering.restaurant.japanese']),
      ('🥡', 'Chinese restaurants', ['catering.restaurant.chinese']),
      ('🥙', 'Greek restaurants', ['catering.restaurant.greek']),
      ('🥖', 'French restaurants', ['catering.restaurant.french']),
      ('🍣', 'Sushi', ['catering.restaurant.sushi']),
      ('🍲', 'Food courts', ['catering.food_court']),
      ('☕', 'Coffee shops', ['catering.cafe.coffee_shop']),
      ('🍰', 'Desserts', ['catering.cafe.dessert']),
      ('🍦', 'Ice cream', ['catering.ice_cream',
          'catering.cafe.ice_cream']),
      ('🧁', 'Bakeries', ['commercial.food_and_drink.bakery']),
      ('🍸', 'Bars & pubs', ['catering.bar', 'catering.pub']),
      ('🎵', 'Nightclubs', ['adult.nightclub']),
      ('🏨', 'Hotels', ['accommodation.hotel']),
      ('🏡', 'Guest houses', ['accommodation.guest_house']),
      ('🛍️', 'Shopping malls', ['commercial.shopping_mall']),
      ('🏬', 'Markets', ['commercial.marketplace']),
      ('👕', 'Clothing stores', ['commercial.clothing']),
      ('🎁', 'Souvenirs', ['commercial.gift_and_souvenir']),
      ('🎨', 'Art galleries', ['entertainment.culture.gallery']),
      ('🏛️', 'Art museums', ['entertainment.museum']),
      ('🗺️', 'Sights', ['tourism.sights']),
      ('🏰', 'Castles', ['tourism.sights.castle']),
      ('🗿', 'Monuments', ['tourism.sights.memorial.monument']),
      ('🏺', 'Archaeological sites',
          ['tourism.sights.archaeological_site']),
      ('🌉', 'Bridges', ['man_made.bridge']),
      ('📷', 'Viewpoints', ['tourism.attraction.viewpoint']),
      ('🌳', 'Parks', ['leisure.park']),
      ('🏖️', 'Beaches', ['beach']),
      ('🎢', 'Theme parks', ['entertainment.theme_park']),
      ('🦁', 'Zoos', ['entertainment.zoo']),
      ('🐠', 'Aquariums', ['entertainment.aquarium']),
      ('🎭', 'Theatres', ['entertainment.culture.theatre']),
      ('🎬', 'Cinemas', ['entertainment.cinema']),
      ('🛝', 'Playgrounds', ['leisure.playground']),
      ('⛪', 'Churches', ['tourism.sights.place_of_worship.church']),
      ('🕌', 'Mosques', ['tourism.sights.place_of_worship.mosque']),
      ('📚', 'Libraries', ['education.library']),
      ('🧖', 'Spas', ['leisure.spa']),
    ];

    String query = '';

    final selected = await showModalBottomSheet<(String, String, List<String>)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final visible = choices.where(
            (item) => item.$2.toLowerCase().contains(query.toLowerCase()),
          ).toList();

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetContext).height * 0.75,
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 13, 20, 17),
                    child: Text(
                      'Browse categories',
                      style: TextStyle(
                        color: darkTeal,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: TextField(
                      autofocus: false,
                      onChanged: (value) =>
                          setSheetState(() => query = value),
                      decoration: const InputDecoration(
                        hintText: 'Search pizza, museums, bridges...',
                        prefixIcon: Icon(Icons.search, color: teal),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: visible.isEmpty
                        ? const Center(
                            child: Text('No matching categories.'),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(
                              left: 14,
                              right: 14,
                              bottom: 24,
                            ),
                            itemCount: visible.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final item = visible[index];
                              return ListTile(
                                leading: Text(
                                  item.$1,
                                  style: const TextStyle(fontSize: 23),
                                ),
                                title: Text(
                                  item.$2,
                                  style: const TextStyle(
                                    color: darkTeal,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onTap: () =>
                                    Navigator.pop(sheetContext, item),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (selected != null && mounted) {
      await _chooseDetailedCategory(selected.$2, selected.$3);
    }
  }

  Widget _buildExploreCategoryGrid() {
    const categories = [
      ('🍽️', 'Restaurants', ExplorePlaceCategory.restaurants,
          AttractionFilter.all),
      ('📍', 'Attractions', ExplorePlaceCategory.attractions,
          AttractionFilter.all),
      ('☕', 'Cafes', ExplorePlaceCategory.cafes,
          AttractionFilter.all),
      ('📷', 'Photo spots', ExplorePlaceCategory.attractions,
          AttractionFilter.photoSpots),
      ('🏛️', 'Museums & art', ExplorePlaceCategory.attractions,
          AttractionFilter.museums),
      ('🌲', 'Parks & nature', ExplorePlaceCategory.attractions,
          AttractionFilter.nature),
      ('🏰', 'Historical sights', ExplorePlaceCategory.attractions,
          AttractionFilter.historical),
      ('⛪', 'Religious sites', ExplorePlaceCategory.attractions,
          AttractionFilter.religiousSites),
      ('🍸', 'Bars', ExplorePlaceCategory.bars,
          AttractionFilter.all),
      ('🎵', 'Nightclubs', ExplorePlaceCategory.nightclubs,
          AttractionFilter.all),
      ('🎭', 'Entertainment', ExplorePlaceCategory.attractions,
          AttractionFilter.entertainment),
    ];

    final visible = categories.take(4).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Categories',
                  style: TextStyle(
                    color: darkTeal,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (widget.trip == null)
                IconButton(
                  tooltip: 'Open destination map',
                  onPressed: _openDestinationInMaps,
                  icon: const Icon(Icons.map_outlined, color: teal),
                ),
              TextButton(
                onPressed: _browseCategories,
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 3.0,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemBuilder: (context, index) {
              final entry = visible[index];
              final selected = widget.trip == null &&
                  _selectedCategory == entry.$3 &&
                  _selectedAttractionFilter == entry.$4;
              return Material(
                color: selected
                    ? teal.withValues(alpha: 0.10)
                    : const Color(0xFFEDF4F7),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => _chooseExploreFilter(
                    entry.$3,
                    filter: entry.$4,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: selected ? Border.all(color: teal) : null,
                    ),
                    child: Row(
                      children: [
                        Text(entry.$1, style: const TextStyle(fontSize: 19)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.$2,
                            maxLines: 2,
                            style: TextStyle(
                              color: darkTeal,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTopSearches() {
    const items = [
      ('Best attractions', ExplorePlaceCategory.attractions,
          AttractionFilter.all),
      ('Restaurants', ExplorePlaceCategory.restaurants,
          AttractionFilter.all),
      ('Photo spots', ExplorePlaceCategory.attractions,
          AttractionFilter.photoSpots),
      ('Museums', ExplorePlaceCategory.attractions,
          AttractionFilter.museums),
      ('Nature', ExplorePlaceCategory.attractions,
          AttractionFilter.nature),
      ('Nightlife', ExplorePlaceCategory.nightclubs,
          AttractionFilter.all),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Top searches',
            style: TextStyle(
              color: darkTeal,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = items[index];
              return ActionChip(
                label: Text(item.$1),
                onPressed: () => _chooseExploreFilter(
                  item.$2,
                  filter: item.$3,
                ),
                side: const BorderSide(color: Color(0xFFDDEBF0)),
                backgroundColor: Colors.white,
                labelStyle: const TextStyle(
                  color: darkTeal,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPlaceSearchField() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: _placeSearchController,
        onChanged: (value) => setState(() => _placeQuery = value),
        decoration: InputDecoration(
          hintText: 'Filter nearby places by name...',
          prefixIcon: const Icon(Icons.search_rounded, color: teal),
          suffixIcon: _placeQuery.isEmpty
              ? null
              : IconButton(
                  onPressed: () => setState(() {
                    _placeQuery = '';
                    _placeSearchController.clear();
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
          filled: true,
          fillColor: Colors.white,
        ),
      ),
    );
  }

  Future<void> _openDestinationInMaps() async {
    final destination = _selectedDestination;
    final center = destination != null
        ? '${destination.city}, ${destination.country}'
        : widget.trip?.destination;
    if (center == null) return;

    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': center,
    });

    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Widget _buildPlaces() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: teal));
    }

    if (_error != null) {
      return _buildMessage(Icons.cloud_off_rounded, _error!, showRetry: true);
    }

    final search = _placeQuery.trim().toLowerCase();
    final matches = search.isEmpty
        ? _places
        : _places.where((place) {
            final value = (
              '${place.name} ${place.category} ${place.address}'
            ).toLowerCase();
            return value.contains(search);
          }).toList();

    if (matches.isEmpty) {
      return _buildMessage(
        Icons.travel_explore_rounded,
        _selectedDestination == null && widget.trip == null
            ? 'Search for a city to discover places.'
            : search.isNotEmpty
                ? 'No loaded places match this search. '
                  'Try another category or search term.'
                : 'No places found in this category.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 25),
      itemCount: matches.length,
      separatorBuilder: (_, _) => const SizedBox(height: 13),
      itemBuilder: (context, index) => _buildPlaceCard(matches[index]),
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
                TextButton(onPressed: () => showGooglePlaceDetails(context, name: place.name,
                  latitude: place.latitude, longitude: place.longitude, address: place.address),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: const Text('Google place details')),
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
          if (widget.trip == null || widget.trip!.canEdit)
            AddPlaceToTripButton(place: place, trip: widget.trip,
              sourceCity: _selectedDestination),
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
