import 'dart:async';

import 'package:flutter/material.dart';
import '../../../shared/widgets/waypoint_design.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../saved/models/saved_place.dart';
import '../../saved/services/saved_place_service.dart';
import '../../saved/widgets/saved_heart_style.dart';
import '../../trips/models/trip.dart';
import '../../trips/models/trip_city_schedule.dart';
import '../../trips/services/itinerary_service.dart';
import '../../trips/services/trip_service.dart';
import '../services/google_place_match_service.dart';
import '../../trips/services/destination_search_service.dart';
import '../models/explore_place.dart';
import '../services/explore_place_service.dart';
import '../widgets/add_place_to_trip_button.dart';
import '../widgets/google_place_details_sheet.dart';
import '../services/native_google_places_service.dart';
import '../services/wikimedia_photo_service.dart';
import '../widgets/google_explore_card.dart';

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
  static const Color muted = Color(0xFF527487);
  static const Color cream = Color(0xFFF8FAFB);
  static const Color gold = Color(0xFFFFB86B);

  final ExplorePlaceService _placeService = ExplorePlaceService();
  final DestinationSearchService _destinationService =
      DestinationSearchService();
  final SavedPlaceService _savedService = SavedPlaceService();
  StreamSubscription<List<SavedPlace>>? _savedSubscription;
  List<SavedPlace> _savedPlaces = const [];
  bool _savedReady = false;
  final Set<String> _pendingSaves = {};

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _pendingPlacesLoad = false;
  final TextEditingController _placeSearchController = TextEditingController();
  String _placeQuery = '';
  List<String>? _customCategories;
  String? _customCategoryLabel;

  ExplorePlaceCategory _selectedCategory = ExplorePlaceCategory.attractions;

  AttractionFilter _selectedAttractionFilter = AttractionFilter.all;

  List<ExplorePlace> _places = [];
  final _googleService = NativeGooglePlacesService();
  final _googleMatch = GooglePlaceMatchService();
  final _itineraryService = ItineraryService();
  final _tripService = TripService();
  List<Map<String, dynamic>> _googlePlaces = [];
  final Map<String, Future<Map<String, dynamic>?>> _googlePhotos = {};
  final _backupImageFutures = <String, Future<String?>>{};
  String? _googleSession;
  bool _googleFallback = false;
  bool _useBackup = false;
  List<Destination> _suggestions = [];

  Destination? _selectedDestination;

  int _placesRequest = 0;
  bool _isLoading = false;
  bool _isSearching = false;
  String? _error;

  Widget _buildPlaceImage(
    ExplorePlace place, {
    double width = 82,
    double height = 82,
  }) {
    return FutureBuilder<String?>(
      future: place.imageUrl.startsWith('https://')
          ? Future.value(place.imageUrl)
          : _backupImageFutures.putIfAbsent(
              place.id,
              () => _placeService.getPlaceImage(place.id),
            ),
      builder: (context, snapshot) {
        final imageUrl = snapshot.data;

        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: height,
            width: width,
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
            height: height,
            width: width,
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
            headers: WikimediaPhotoService.imageHeaders(imageUrl),
            height: height,
            width: width,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                height: height,
                width: width,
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
    _listenToSavedPlaces();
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

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active && !_savedReady) {
      _listenToSavedPlaces();
    }
    if (!oldWidget.active && widget.active && _pendingPlacesLoad) {
      _reloadSelectedPlaces();
    }
  }

  bool get _compactTripExplore => widget.trip != null && !widget.resultsOnly;

  bool get _popularSelected =>
      _customCategories == null &&
      _selectedCategory == ExplorePlaceCategory.attractions &&
      _selectedAttractionFilter == AttractionFilter.all;

  String get _resultsLabel => _popularSelected && _compactTripExplore
      ? 'Top places'
      : _customCategoryLabel ??
            (_selectedCategory == ExplorePlaceCategory.attractions &&
                    _selectedAttractionFilter != AttractionFilter.all
                ? _selectedAttractionFilter.label
                : _selectedCategory.label);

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

  String get _googleCategory {
    if (_customCategoryLabel != null) return _customCategoryLabel!;
    if (_selectedCategory != ExplorePlaceCategory.attractions) {
      return switch (_selectedCategory) {
        ExplorePlaceCategory.restaurants => 'best restaurants',
        ExplorePlaceCategory.cafes => 'popular cafes and coffee shops',
        ExplorePlaceCategory.bars => 'popular bars and pubs',
        ExplorePlaceCategory.nightclubs => 'popular nightclubs',
        _ => _selectedCategory.label,
      };
    }
    return switch (_selectedAttractionFilter) {
      AttractionFilter.all => 'popular tourist attractions and landmarks',
      AttractionFilter.historical => 'historic landmarks and monuments',
      AttractionFilter.religiousSites =>
        'religious landmarks and places of worship',
      AttractionFilter.museums => 'museums and art galleries',
      AttractionFilter.nature => 'parks and gardens',
      AttractionFilter.photoSpots => 'scenic landmarks and viewpoints',
      AttractionFilter.entertainment => 'entertainment and amusement parks',
    };
  }

  String get _googleIncludedType {
    if (_customCategoryLabel != null) return '';
    return switch (_selectedCategory) {
      ExplorePlaceCategory.restaurants => 'restaurant',
      ExplorePlaceCategory.cafes => 'cafe',
      ExplorePlaceCategory.bars => 'bar',
      ExplorePlaceCategory.nightclubs => 'night_club',
      ExplorePlaceCategory.attractions => '',
    };
  }

  Future<void> _loadPlaces({
    required double latitude,
    required double longitude,
  }) async {
    // Do not spend a Places search quota while the workspace is on another tab.
    if (_compactTripExplore && !widget.active) {
      _pendingPlacesLoad = true;
      return;
    }
    _pendingPlacesLoad = false;
    final request = ++_placesRequest;
    final previousSession = _googleSession;
    _googleSession = null;
    if (previousSession != null) {
      await _googleService.releaseSearch(previousSession);
    }
    if (!mounted || request != _placesRequest) return;
    final countryCode =
        _selectedDestination?.countryCode ?? widget.trip?.countryCode;
    setState(() {
      _isLoading = true;
      _error = null;
      _places = [];
      _googlePlaces = [];
      _googlePhotos.clear();
      _googleFallback = false;
    });

    final useGoogle = NativeGooglePlacesService.supported && !_useBackup;
    if (useGoogle) {
      final session = '${DateTime.now().microsecondsSinceEpoch}-$request';
      _googleSession = session;
      final city =
          _selectedDestination?.displayName ?? widget.trip?.destination ?? '';
      final categorical = _placeQuery.trim().isEmpty;
      final query = categorical ? _googleCategory : _placeQuery.trim();
      try {
        final google = await _googleService.search(
          query: '$query in $city',
          latitude: latitude,
          longitude: longitude,
          session: session,
          countryCode: countryCode ?? '',
          categorical: categorical,
          includedType: categorical ? _googleIncludedType : '',
        );
        if (!mounted || request != _placesRequest) return;
        if (google.isNotEmpty) {
          setState(() {
            _googlePlaces = google;
            _isLoading = false;
          });
          return;
        }
      } catch (error) {
        debugPrint('Google Explore search unavailable: ${error.runtimeType}');
        // Show independently sourced results if Google fails or quota is reached.
      }
      if (!mounted || request != _placesRequest) return;
      _googleFallback = true;
    }

    try {
      final results = await _placeService.getPlaces(
        latitude: latitude,
        longitude: longitude,
        category: _selectedCategory,
        attractionFilter: _selectedAttractionFilter,
        overrideCategories: _customCategories,
        displayCategory: _customCategoryLabel,
        strictLocation: countryCode?.isNotEmpty == true,
        expectedCountryCode: countryCode,
        prioritizeQuality: true,
        nameQuery: _placeQuery.trim().isEmpty ? null : _placeQuery.trim(),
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
      _placeQuery = '';
      _placeSearchController.clear();
      _useBackup = false;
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
      _useBackup = false;
      _placeQuery = '';
      _placeSearchController.clear();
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

  void _listenToSavedPlaces() {
    _savedSubscription?.cancel();
    _savedSubscription = _savedService.getSavedPlaces().listen(
      (places) {
        if (!mounted) return;
        setState(() {
          _savedPlaces = places;
          _savedReady = true;
        });
      },
      onError: (Object error) {
        if (mounted) setState(() => _savedReady = false);
      },
    );
  }

  List<SavedPlace> _matchingSaved(String id, {String? googleId}) => _savedPlaces
      .where((place) => place.matchesIdentity(placeId: id, googleId: googleId))
      .toList();

  String _saveKey(String id, String? googleId) =>
      googleId?.isNotEmpty == true ? 'google_$googleId' : id;

  Future<void> _changeSaved(SavedPlace place) async {
    if (!_savedReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Saved Places is still loading. Try again.', kind: WaypointNoticeKind.warning),
      );
      return;
    }
    final key = _saveKey(place.id, place.googlePlaceId);
    if (!_pendingSaves.add(key)) return;
    final existing = _matchingSaved(place.id, googleId: place.googlePlaceId);
    final removing = existing.isNotEmpty;
    try {
      if (removing) {
        await _savedService.removePlaces(existing.map((item) => item.id));
      } else {
        await _savedService.savePlace(place);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice(
          removing ? 'Removed from Saved Places.' : 'Added to Saved Places.',
          kind: WaypointNoticeKind.success,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          waypointNotice('Could not update Saved Places.', kind: WaypointNoticeKind.error),
        );
      }
    } finally {
      _pendingSaves.remove(key);
    }
  }

  Future<void> _toggleSaved(ExplorePlace place) async {
    final savedPlace = SavedPlace(
      id: place.id,
      name: place.name,
      city: _selectedDestination?.city ?? widget.trip?.city ?? '',
      country: _selectedDestination?.country ?? widget.trip?.country ?? '',
      address: place.address,
      latitude: place.latitude,
      longitude: place.longitude,
      imageUrl: place.imageUrl,
      googlePlaceId: place.googlePlaceId,
      description: [
        place.category,
        place.address,
        place.description,
      ].where((value) => value.isNotEmpty).join(' • '),
    );
    await _changeSaved(savedPlace);
  }

  @override
  void dispose() {
    _savedSubscription?.cancel();
    final session = _googleSession;
    if (session != null) {
      _googleService.releaseSearch(session);
    }
    _googlePhotos.clear();
    _backupImageFutures.clear();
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
    if (_compactTripExplore && trip != null) {
      return _buildTripExplore(trip);
    }

    return Scaffold(
      backgroundColor: cream,
      appBar: widget.resultsOnly
          ? AppBar(title: Text(_customCategoryLabel ?? _selectedCategory.label))
          : null,
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.resultsOnly) ...[
                    if (trip == null) ...[
                      _buildHeader(),
                      const SizedBox(height: 16),
                      _buildSearchField(),
                      if (_suggestions.isNotEmpty) _buildSuggestions(),
                    ] else if (trip.destinations.length > 1) ...[
                      const SizedBox(height: 18),
                      _tripCityPicker(trip),
                    ],
                    if (trip == null) ...[
                      const SizedBox(height: 18),
                      _buildExploreCategoryGrid(),
                    ],
                  ],
                  if (widget.resultsOnly &&
                      (trip?.destinations.length ?? 0) > 1)
                    _tripCityPicker(trip!),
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
                            '$_resultsLabel in ${_selectedDestination?.city ?? widget.trip?.city ?? 'your destination'}',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: darkTeal,
                            ),
                          ),
                        ),
                        Text(
                          _googlePlaces.isNotEmpty ? '' : '',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF5E5E5E),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!_isLoading &&
                      NativeGooglePlacesService.supported &&
                      (_googlePlaces.isNotEmpty ||
                          _googleFallback ||
                          _useBackup))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _googlePlaces.isNotEmpty
                                  ? 'Discover places from Google Maps'
                                  : _googleFallback
                                  ? 'Google unavailable · showing places'
                                  : 'Browsing places',
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          if (_googlePlaces.isNotEmpty)
                            IconButton(
                              tooltip: 'About these results',
                              onPressed: _showGoogleRankingInfo,
                              icon: const Icon(
                                Icons.info_outline,
                                color: teal,
                                size: 20,
                              ),
                            ),
                          TextButton(
                            onPressed: () {
                              setState(
                                () => _useBackup = _googlePlaces.isNotEmpty,
                              );
                              _reloadSelectedPlaces();
                            },
                            child: Text(
                              _googlePlaces.isNotEmpty ? 'Other places' : '',
                            ),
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

  Widget _buildTripExplore(Trip trip) {
    final city = _selectedDestination?.city ?? trip.city ?? trip.destination;
    return ListView(
      key: const PageStorageKey('trip-explore-home'),
      padding: EdgeInsets.only(
        top: 18,
        bottom: 100 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (trip.destinations.length > 1) _tripCityPicker(trip),
        _buildExploreCategoryGrid(),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$_resultsLabel in $city',
                  style: const TextStyle(
                    color: darkTeal,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (!_popularSelected)
                TextButton(
                  onPressed: () =>
                      _chooseExploreFilter(ExplorePlaceCategory.attractions),
                  child: const Text('Reset'),
                ),
            ],
          ),
        ),
        if (_isLoading || _pendingPlacesLoad)
          const SizedBox(
            height: 235,
            child: Center(child: CircularProgressIndicator(color: teal)),
          )
        else if (_error != null)
          _buildMessage(Icons.cloud_off_rounded, _error!, showRetry: true)
        else if (_googlePlaces.isEmpty && _places.isEmpty)
          _buildMessage(
            Icons.travel_explore_rounded,
            'No places found in this category.',
            showRetry: true,
          )
        else ...[
          _tripPlaceCarousel(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _googlePlaces.isNotEmpty ? '' : '',
                    style: const TextStyle(color: Colors.black54, fontSize: 11),
                  ),
                ),
                if (_googlePlaces.isNotEmpty)
                  TextButton(
                    onPressed: _showGoogleRankingInfo,
                    child: const Text('About results'),
                  ),
                if (NativeGooglePlacesService.supported)
                  TextButton(
                    onPressed: () {
                      setState(() => _useBackup = _googlePlaces.isNotEmpty);
                      _reloadSelectedPlaces();
                    },
                    child: Text(_googlePlaces.isNotEmpty ? 'Other places' : ''),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String get _exploreCityCountry {
    final destination = _selectedDestination;
    if (destination != null) {
      return [
        destination.city,
        destination.country,
      ].where((part) => part.trim().isNotEmpty).join(', ');
    }
    final trip = widget.trip;
    if (trip == null) {
      return '';
    }
    return [
      trip.city ?? '',
      trip.country ?? '',
    ].where((part) => part.trim().isNotEmpty).join(', ');
  }

  Widget _tripPlaceCarousel({List<ExplorePlace>? backupPlaces}) {
    final google = _googlePlaces.isNotEmpty;
    final places = backupPlaces ?? _places;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth * .72)
            .clamp(220.0, 290.0)
            .toDouble();
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final height = 330.0 + (scale > 1 ? (scale - 1) * 160 : 0);
        return SizedBox(
          height: height,
          child: ListView.separated(
            key: ValueKey('explore-carousel-$_placesRequest'),
            scrollDirection: Axis.horizontal,
            scrollCacheExtent: const .pixels(0),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: google ? _googlePlaces.length : places.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              if (google) {
                final place = _googlePlaces[index];
                return SizedBox(
                  width: width,
                  child: GoogleExploreCard(
                    key: ValueKey(place['id']),
                    place: place,
                    category:
                        _customCategoryLabel ??
                        (_selectedCategory ==
                                    ExplorePlaceCategory.attractions &&
                                _selectedAttractionFilter !=
                                    AttractionFilter.all
                            ? _selectedAttractionFilter.label
                            : _selectedCategory.label),
                    compact: true,
                    locationLabel: _exploreCityCountry,
                    loadPhoto: () => _googlePhoto(place),
                    onAdd: widget.trip == null || widget.trip!.canEdit
                        ? () => _addGooglePlace(place)
                        : null,
                    onSave: () => _toggleGoogleSaved(place),
                    saved: _matchingSaved(
                      'google_${place['id']}',
                      googleId: place['id']?.toString(),
                    ).isNotEmpty,
                  ),
                );
              }
              return SizedBox(
                width: width,
                child: _tripBackupCard(
                  places[index],
                  isSaved: _matchingSaved(
                    places[index].id,
                    googleId: places[index].googlePlaceId,
                  ).isNotEmpty,
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _tripBackupCard(ExplorePlace place, {required bool isSaved}) {
    void details() => showGooglePlaceDetails(
      context,
      name: place.name,
      latitude: place.latitude,
      longitude: place.longitude,
      address: place.address,
    );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFDCE9EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: details,
            child: _buildPlaceImage(place, width: double.infinity, height: 135),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: details,
                    child: Text(
                      place.name,
                      style: const TextStyle(
                        color: darkTeal,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    place.category,
                    style: const TextStyle(
                      color: teal,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_exploreCityCountry.isNotEmpty ||
                      place.address.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _exploreCityCountry.isNotEmpty
                                  ? _exploreCityCountry
                                  : place.address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: details,
                    child: const Text('View details'),
                  ),
                ),
                if (widget.trip == null || widget.trip!.canEdit)
                  AddPlaceToTripButton(
                    place: place,
                    trip: widget.trip,
                    sourceCity: _selectedDestination,
                  ),
                IconButton(
                  tooltip: isSaved ? 'Remove from saved' : 'Save place',
                  onPressed: () => _toggleSaved(place),
                  icon: Icon(
                    isSaved
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: SavedHeartStyle.color,
                  ),
                ),
              ],
            ),
          ),
        ],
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
    final index = cities.indexWhere(
      (city) => city.displayName == _selectedDestination?.displayName,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Explore a city',
            style: TextStyle(color: darkTeal, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            key: ValueKey(index),
            initialValue: index < 0 ? 0 : index,
            isExpanded: true,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.location_on_outlined, color: teal),
              filled: false,
              fillColor: Colors.white,
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFC9D7DC)),
              ),
            ),
            items: [
              for (var i = 0; i < cities.length; i++)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    cities[i].displayName,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) _selectDestination(cities[value]);
            },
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
              labelText: 'Search city or destination',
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
                        final session = _googleSession;
                        if (session != null) {
                          _googleService.releaseSearch(session);
                        }
                        ++_placesRequest;
                        setState(() {
                          _googleSession = null;
                          _googlePlaces = [];
                          _googlePhotos.clear();
                          _googleFallback = false;
                          _useBackup = false;
                          _isLoading = false;
                          _error = null;
                          _placeQuery = '';
                          _placeSearchController.clear();
                          _suggestions = [];
                          _selectedDestination = null;
                          _places = [];
                        });
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: false,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.fromLTRB(0, 14, 0, 5),
              border: UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFFC9D7DC)),
              ),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: teal.withValues(alpha: 0.10)),
              ),
              focusedBorder: UnderlineInputBorder(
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
    setState(() {
      _selectedCategory = category;
      _selectedAttractionFilter = filter;
      _customCategories = null;
      _customCategoryLabel = null;
      _useBackup = false;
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

  Future<void> _chooseDetailedCategory(String label, List<String> keys) async {
    setState(() {
      _selectedCategory = ExplorePlaceCategory.attractions;
      _selectedAttractionFilter = AttractionFilter.all;
      _customCategories = keys;
      _customCategoryLabel = label;
      _useBackup = false;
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
      ('📍', 'Popular places', []),
      ('🍽️', 'Restaurants', ['catering.restaurant']),
      ('☕', 'Cafes', ['catering.cafe']),
      (
        '🍕',
        'Pizza',
        ['catering.fast_food.pizza', 'catering.restaurant.pizza'],
      ),
      ('🍝', 'Italian restaurants', ['catering.restaurant.italian']),
      ('🥢', 'Japanese restaurants', ['catering.restaurant.japanese']),
      ('🥡', 'Chinese restaurants', ['catering.restaurant.chinese']),
      ('🥙', 'Greek restaurants', ['catering.restaurant.greek']),
      ('🥖', 'French restaurants', ['catering.restaurant.french']),
      ('🍣', 'Sushi', ['catering.restaurant.sushi']),
      ('🍲', 'Food courts', ['catering.food_court']),
      ('☕', 'Coffee shops', ['catering.cafe.coffee_shop']),
      ('🍰', 'Desserts', ['catering.cafe.dessert']),
      ('🍦', 'Ice cream', ['catering.ice_cream', 'catering.cafe.ice_cream']),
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
      ('🏺', 'Archaeological sites', ['tourism.sights.archaeological_site']),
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
          final visible = choices
              .where(
                (item) => item.$2.toLowerCase().contains(query.toLowerCase()),
              )
              .toList();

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
                      onChanged: (value) => setSheetState(() => query = value),
                      decoration: const InputDecoration(
                        labelText: 'Search categories',
                        prefixIcon: Icon(Icons.search, color: teal),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: visible.isEmpty
                        ? const Center(child: Text('No matching categories.'))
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
                                onTap: () => Navigator.pop(sheetContext, item),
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
      if (selected.$3.isEmpty) {
        await _chooseExploreFilter(ExplorePlaceCategory.attractions);
      } else if (selected.$2 == 'Restaurants') {
        await _chooseExploreFilter(ExplorePlaceCategory.restaurants);
      } else if (selected.$2 == 'Cafes') {
        await _chooseExploreFilter(ExplorePlaceCategory.cafes);
      } else {
        await _chooseDetailedCategory(selected.$2, selected.$3);
      }
    }
  }

  Widget _buildExploreCategoryGrid() {
    const categories = [
      (
        '🍽️',
        'Restaurants',
        ExplorePlaceCategory.restaurants,
        AttractionFilter.all,
      ),
      (
        '📍',
        'Attractions',
        ExplorePlaceCategory.attractions,
        AttractionFilter.all,
      ),
      ('☕', 'Cafes', ExplorePlaceCategory.cafes, AttractionFilter.all),
      (
        '📷',
        'Photo spots',
        ExplorePlaceCategory.attractions,
        AttractionFilter.photoSpots,
      ),
      (
        '🏛️',
        'Museums & art',
        ExplorePlaceCategory.attractions,
        AttractionFilter.museums,
      ),
      (
        '🌲',
        'Parks & nature',
        ExplorePlaceCategory.attractions,
        AttractionFilter.nature,
      ),
      (
        '🏰',
        'Historical sights',
        ExplorePlaceCategory.attractions,
        AttractionFilter.historical,
      ),
      (
        '⛪',
        'Religious sites',
        ExplorePlaceCategory.attractions,
        AttractionFilter.religiousSites,
      ),
      ('🍸', 'Bars', ExplorePlaceCategory.bars, AttractionFilter.all),
      (
        '🎵',
        'Nightclubs',
        ExplorePlaceCategory.nightclubs,
        AttractionFilter.all,
      ),
      (
        '🎭',
        'Entertainment',
        ExplorePlaceCategory.attractions,
        AttractionFilter.entertainment,
      ),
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
                  'Browse categories',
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
              final selected =
                  (!_compactTripExplore || !_popularSelected) &&
                  _customCategories == null &&
                  _selectedCategory == entry.$3 &&
                  _selectedAttractionFilter == entry.$4;
              return Material(
                color: selected
                    ? teal.withValues(alpha: 0.10)
                    : const Color(0xFFEDF4F7),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => _chooseExploreFilter(entry.$3, filter: entry.$4),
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

  void _showGoogleRankingInfo() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('About these results'),
        content: const Text(
          'Explore shows places in the order returned by Google Places '
          'Text Search for the selected city and category. Results are '
          'limited to the chosen country and nearby area, and places that '
          'are permanently closed are excluded. Google Places API results '
          'may differ from rankings in the Google Maps or Google Search apps.',
        ),
        actions: [
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse('https://support.google.com/business/answer/7091'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Learn more'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _reloadSelectedPlaces() {
    final destination = _selectedDestination;
    if (destination != null) {
      _loadPlaces(
        latitude: destination.latitude,
        longitude: destination.longitude,
      );
    } else if (widget.trip?.latitude != null &&
        widget.trip?.longitude != null) {
      _loadPlaces(
        latitude: widget.trip!.latitude!,
        longitude: widget.trip!.longitude!,
      );
    }
  }

  Future<Map<String, dynamic>?> _googlePhoto(Map<String, dynamic> place) {
    final session = _googleSession;
    final id = place['id'] as String;
    if (session == null) return Future.value(null);
    final label =
        _customCategoryLabel ??
        (_selectedCategory == ExplorePlaceCategory.attractions &&
                _selectedAttractionFilter != AttractionFilter.all
            ? _selectedAttractionFilter.label
            : _selectedCategory.label);
    return _googlePhotos.putIfAbsent(id, () async {
      final lat = place['latitude'] as num?;
      final lon = place['longitude'] as num?;
      // Prefer the photo attached to this exact Google Place ID.
      if (place['hasPhoto'] == true && session == _googleSession) {
        final photo = await _googleService.photo(session, id);
        if ((photo?['photoUrl']?.toString() ?? '').startsWith('https://')) {
          return photo;
        }
      }
      if (WikimediaPhotoService.eligibleCategory(label) &&
          lat != null &&
          lon != null) {
        final wiki = await WikimediaPhotoService.photo(
          name: place['name']?.toString() ?? '',
          latitude: lat.toDouble(),
          longitude: lon.toDouble(),
        );
        if (wiki != null) return wiki;
      }
      return null;
    });
  }

  Future<void> _toggleGoogleSaved(Map<String, dynamic> google) async {
    final googleId = google['id']?.toString() ?? '';
    if (googleId.isEmpty) return;
    // Place IDs are exempt from Google's caching restriction. Keep Google
    // photos, names, addresses and coordinates live rather than in Firestore.
    final savedPlace = SavedPlace(
      id: 'google_$googleId',
      name: 'Saved place',
      country: '',
      googlePlaceId: googleId,
    );
    await _changeSaved(savedPlace);
  }

  Future<Trip?> _chooseGoogleTrip() async {
    if (widget.trip != null) return widget.trip;
    final trips = (await _tripService.getMyTrips().first)
        .where((item) => item.canEdit)
        .toList();
    if (!mounted) return null;
    if (trips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Create a trip before adding places.', kind: WaypointNoticeKind.warning),
      );
      return null;
    }
    return showDialog<Trip>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Choose a trip'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: trips.length,
            itemBuilder: (context, index) => ListTile(
              title: Text(trips[index].displayTitle),
              onTap: () => Navigator.pop(dialogContext, trips[index]),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Future<void> _addGooglePlace(Map<String, dynamic> google) async {
    final googleId = google['id']?.toString() ?? '';
    final lat = (google['latitude'] as num?)?.toDouble();
    final lon = (google['longitude'] as num?)?.toDouble();
    if (googleId.isEmpty || lat == null || lon == null) return;
    try {
      final trip = await _chooseGoogleTrip();
      if (trip == null || !mounted || !trip.canEdit) return;
      final schedule = trip.citySchedule;
      var first = DateUtils.dateOnly(trip.startDate);
      var last = DateUtils.dateOnly(trip.endDate);
      String? cityKey;
      if (schedule != null) {
        final index = schedule.cityIndexForPlace(lat, lon);
        if (index == null) {
          throw StateError('This place is outside your scheduled cities.');
        }
        cityKey = TripCitySchedule.key(schedule.destinations[index]);
        first = TripCitySchedule.dateFor(
          trip.startDate,
          schedule.firstDay(index),
        );
        last = TripCitySchedule.dateFor(
          trip.startDate,
          schedule.lastDay(index),
        );
      } else if (trip.destinations.length > 1) {
        throw StateError('This multi-city trip needs a city-day schedule.');
      }
      final day = await showDatePicker(
        context: context,
        initialDate: first,
        firstDate: first,
        lastDate: last,
        helpText: 'Choose the day for this place',
      );
      if (day == null || !mounted) return;

      final independent = await _googleMatch.findIndependentMatch(
        google,
        service: _placeService,
        countryCode: _selectedDestination?.countryCode ?? trip.countryCode,
      );
      if (!mounted) return;
      if (independent != null) {
        await _itineraryService.addPlaceToItinerary(
          tripId: trip.id,
          date: day,
          time: '',
          placeId: independent.id,
          title: independent.name,
          category: independent.category,
          address: independent.address,
          latitude: independent.latitude,
          longitude: independent.longitude,
          cityKey: cityKey,
          googlePlaceId: googleId,
        );
      } else {
        await _itineraryService.addGooglePlaceReference(
          tripId: trip.id,
          date: day,
          googlePlaceId: googleId,
          selectedLatitude: lat,
          selectedLongitude: lon,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Place added to itinerary.', kind: WaypointNoticeKind.success),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        waypointNotice('Could not add this place: $error', kind: WaypointNoticeKind.error),
      );
    }
  }

  Widget _buildPlaceSearchField() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: _placeSearchController,
        onChanged: (value) => setState(() => _placeQuery = value),
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _reloadSelectedPlaces(),
        decoration: InputDecoration(
          labelText: 'Search places by name',
          prefixIcon: const Icon(Icons.search_rounded, color: teal),
          suffixIcon: _placeQuery.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    setState(() {
                      _placeQuery = '';
                      _placeSearchController.clear();
                    });
                    _reloadSelectedPlaces();
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
          filled: false,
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

  /// Keep Explore horizontally swipeable for popular places, filtered
  /// categories and typed searches. Only Saved Places uses a vertical list.
  Widget _buildPlaces() {
    if (_isLoading || _pendingPlacesLoad) {
      return const Center(child: CircularProgressIndicator(color: teal));
    }

    if (_error != null) {
      return _buildMessage(Icons.cloud_off_rounded, _error!, showRetry: true);
    }

    final search = _placeQuery.trim().toLowerCase();
    final matches = search.isEmpty
        ? _places
        : _places
              .where(
                (place) => '${place.name} ${place.category} ${place.address}'
                    .toLowerCase()
                    .contains(search),
              )
              .toList();

    if (_googlePlaces.isEmpty && matches.isEmpty) {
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

    return ListView(
      key: const PageStorageKey('explore-horizontal-results'),
      padding: EdgeInsets.only(bottom: _compactTripExplore ? 100 : 25),
      children: [_tripPlaceCarousel(backupPlaces: matches)],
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
