import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../models/trip.dart';
import '../models/itinerary_activity.dart';
import '../services/destination_search_service.dart';
import '../services/smart_itinerary_service.dart';
import '../services/trip_service.dart';
import '../widgets/destination_search_field.dart';
import '../widgets/trip_creation_calendar.dart';
import 'trip_details_screen.dart';

class CreateTripScreen extends StatefulWidget {
  const CreateTripScreen({super.key});

  @override
  State<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends State<CreateTripScreen> {
  static const teal = Color(0xFF176873);
  static const darkTeal = Color(0xFF123F46);
  static const cream = Color(0xFFF8F5EC);
  static const muted = Color(0xFF657575);

  final _destinationController = TextEditingController();
  final _destinationService = DestinationSearchService();
  final _exploreService = ExplorePlaceService();
  final _tripService = TripService();
  final _smartService = SmartItineraryService();

  final List<Destination> _destinations = [];
  final Map<String, ExplorePlace> _selectedPlaces = {};
  final Map<String, String> _imageUrls = {};
  final Set<String> _interests = {};

  DateTime? _startDate;
  DateTime? _endDate;
  int _step = 0;
  int _travelers = 1;
  bool _addingDestination = true;
  bool _findingPopular = false;
  bool _loadingPlaces = false;
  bool _includeMorePlaces = true;
  bool _isSaving = false;
  String? _placesError;
  String? _creationError;
  String _creationStatus = '';
  String? _loadedPlaceKey;
  List<ExplorePlace> _recommendations = [];

  static const _popular = [
    ('New York City', 'United States', '🇺🇸'),
    ('London', 'United Kingdom', '🇬🇧'),
    ('Paris', 'France', '🇫🇷'),
    ('Tokyo', 'Japan', '🇯🇵'),
    ('Rome', 'Italy', '🇮🇹'),
    ('Barcelona', 'Spain', '🇪🇸'),
    ('Reykjavik', 'Iceland', '🇮🇸'),
    ('Bali', 'Indonesia', '🇮🇩'),
  ];

  static const _preferences = [
    ('🗽', 'Top sights', 'History'),
    ('🍜', 'Food & drink', 'Food'),
    ('🏛️', 'Museums & culture', 'Museums'),
    ('🌲', 'Parks & nature', 'Nature'),
    ('🛍️', 'Shopping', 'Shopping'),
    ('🍸', 'Bars & nightlife', 'Nightlife'),
    ('🎨', 'Art & galleries', 'Art'),
    ('🏖️', 'Beaches', 'Beaches'),
  ];

  @override
  void dispose() {
    _destinationController.dispose();
    _destinationService.dispose();
    _exploreService.dispose();
    super.dispose();
  }

  int get _tripDays {
    if (_startDate == null || _endDate == null) return 1;
    return _endDate!.difference(_startDate!).inDays + 1;
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }

  String? _cityPhoto(String city) {
    final value = city.toLowerCase();
    if (value.contains('rome')) {
      return 'https://images.unsplash.com/photo-1552832230-c0197dd311b5?w=850';
    }
    if (value.contains('paris')) {
      return 'https://images.unsplash.com/photo-1502602898657-3e91760cbb34?w=850';
    }
    if (value.contains('barcelona')) {
      return 'https://images.unsplash.com/photo-1583422409516-2895a77efded?w=850';
    }
    if (value.contains('new york')) {
      return 'https://images.unsplash.com/photo-1485871981521-5b1fd3805eee?w=850';
    }
    if (value.contains('santorini')) {
      return 'https://images.unsplash.com/photo-1570077188670-e3a8d69ac5ff?w=850';
    }
    if (value.contains('tokyo')) {
      return 'https://images.unsplash.com/photo-1540959733332-eab4deabeeaf?w=850';
    }
    if (value.contains('london')) {
      return 'https://images.unsplash.com/photo-1513635269975-59663e0ac1ad?w=850';
    }
    return null;
  }

  void _addDestination(Destination destination) {
    final exists = _destinations.any(
      (item) =>
          item.city.toLowerCase() == destination.city.toLowerCase() &&
          item.countryCode == destination.countryCode,
    );
    if (exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Destination already selected.')),
      );
      return;
    }

    setState(() {
      _destinations.add(destination);
      _addingDestination = false;
      _destinationController.clear();
      _loadedPlaceKey = null;
    });
  }

  Future<void> _selectPopular(String city, String country) async {
    if (_findingPopular) return;
    setState(() => _findingPopular = true);

    try {
      final matches = await _destinationService.search(city);
      if (!mounted) return;

      final matchingCountry = matches.where(
        (destination) =>
            destination.country.toLowerCase() == country.toLowerCase(),
      );
      final exact = matchingCountry.where(
        (destination) =>
            destination.city.toLowerCase() == city.toLowerCase(),
      );

      final destination = exact.isNotEmpty
          ? exact.first
          : matchingCountry.isNotEmpty
              ? matchingCountry.first
              : null;

      if (destination == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Search for $city to select a destination.')),
        );
        return;
      }

      _addDestination(destination);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not search destinations.')),
      );
    } finally {
      if (mounted) setState(() => _findingPopular = false);
    }
  }

  void _selectCalendarDate(DateTime date) {
    setState(() {
      if (_startDate == null || _endDate != null || date.isBefore(_startDate!)) {
        _startDate = date;
        _endDate = null;
      } else {
        _endDate = date;
      }
    });
  }

  void _nextStep() {
    if (_step == 0 && _destinations.isEmpty) {
      _showMessage('Select at least one destination.');
      return;
    }
    if (_step == 1 && (_startDate == null || _endDate == null)) {
      _showMessage('Select your departure and return dates.');
      return;
    }
    if (_step >= 5) return;

    setState(() => _step++);

    if (_step == 4) {
      _loadRecommendations();
    }
  }

  void _previousStep() {
    if (_isSaving) return;
    if (_step == 0) {
      Navigator.pop(context);
      return;
    }
    setState(() => _step--);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _loadRecommendations() async {
    if (_destinations.isEmpty || _loadingPlaces) return;

    final city = _destinations.first;
    final sortedInterests = _interests.toList()..sort();
    final key = '${city.latitude},${city.longitude}:${sortedInterests.join(',')}';
    if (_loadedPlaceKey == key) return;

    setState(() {
      _loadingPlaces = true;
      _placesError = null;
      _recommendations = [];
    });

    try {
      final requests = <Future<List<ExplorePlace>>>[
        _exploreService.getPlaces(
          latitude: city.latitude,
          longitude: city.longitude,
          category: ExplorePlaceCategory.attractions,
        ),
        if (_interests.contains('Food'))
          _exploreService.getPlaces(
            latitude: city.latitude,
            longitude: city.longitude,
            category: ExplorePlaceCategory.restaurants,
          ),
        if (_interests.contains('Museums') || _interests.contains('Art'))
          _exploreService.getPlaces(
            latitude: city.latitude,
            longitude: city.longitude,
            category: ExplorePlaceCategory.attractions,
            attractionFilter: AttractionFilter.museums,
          ),
        if (_interests.contains('Nightlife'))
          _exploreService.getPlaces(
            latitude: city.latitude,
            longitude: city.longitude,
            category: ExplorePlaceCategory.bars,
          ),
        if (_interests.contains('Nature'))
          _exploreService.getPlaces(
            latitude: city.latitude,
            longitude: city.longitude,
            category: ExplorePlaceCategory.attractions,
            attractionFilter: AttractionFilter.nature,
          ),
      ];

      final results = await Future.wait(
        requests.map((request) async {
          try {
            return await request;
          } catch (_) {
            return <ExplorePlace>[];
          }
        }),
      );
      if (!mounted) return;

      final unique = <String, ExplorePlace>{};
      for (final places in results) {
        for (final place in places) {
          unique.putIfAbsent(place.id, () => place);
        }
      }

      setState(() {
        _recommendations = unique.values.take(45).toList();
        _placesError = _recommendations.isEmpty
            ? 'No places found. Check your Geoapify key or try another city.'
            : null;
        _loadedPlaceKey = key;
      });

      for (final place in _recommendations.take(8)) {
        _loadPreviewImage(place);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _placesError = 'Could not load places: $error');
    } finally {
      if (mounted) setState(() => _loadingPlaces = false);
    }
  }

  Future<void> _loadPreviewImage(ExplorePlace place) async {
    if (_imageUrls.containsKey(place.id)) return;
    try {
      final url = await _exploreService.getPlaceImage(place.id);
      if (!mounted || url == null || url.isEmpty) return;
      setState(() => _imageUrls[place.id] = url);
    } catch (_) {}
  }

  ExplorePlace _withImage(ExplorePlace place) => ExplorePlace(
        id: place.id,
        name: place.name,
        category: place.category,
        latitude: place.latitude,
        longitude: place.longitude,
        address: place.address,
        description: place.description,
        imageUrl: _imageUrls[place.id] ?? place.imageUrl,
      );

  void _togglePlace(ExplorePlace place) {
    if (_selectedPlaces.containsKey(place.id)) {
      setState(() => _selectedPlaces.remove(place.id));
      return;
    }

    final cap = (_tripDays * 5).clamp(5, 60);
    if (_selectedPlaces.length >= cap) {
      _showMessage('Select up to $cap places for this trip.');
      return;
    }

    setState(() => _selectedPlaces[place.id] = place);
    _loadPreviewImage(place);
  }

  void _selectAllPlaces() {
    final cap = (_tripDays * 5).clamp(5, 60);
    setState(() {
      for (final place in _recommendations) {
        if (_selectedPlaces.length >= cap) break;
        _selectedPlaces[place.id] = place;
      }
    });
  }

  Future<void> _createTrip({required bool automatic}) async {
    if (_isSaving || _destinations.isEmpty || _startDate == null ||
        _endDate == null) {
      return;
    }

    setState(() {
      _isSaving = true;
      _creationError = null;
      _creationStatus = automatic
          ? 'Organizing places by distance and day'
          : 'Preparing your trip';
      _step = 6;
    });

    String? createdId;

    try {
      final primary = _destinations.first;
      final selected = _selectedPlaces.values.map(_withImage).toList();
      final recommended = _recommendations.map(_withImage).toList();

      final activities = automatic
          ? _smartService.buildPlan(
              startDate: _startDate!,
              endDate: _endDate!,
              latitude: primary.latitude,
              longitude: primary.longitude,
              selectedPlaces: selected,
              recommendations: recommended,
              addRecommendedPlaces: _includeMorePlaces,
            )
          : <ItineraryActivity>[];

      setState(() => _creationStatus = 'Creating your trip');

      createdId = await _tripService.createTrip(
        destination: primary.displayName,
        startDate: _startDate!,
        endDate: _endDate!,
        travelers: _travelers,
        interests: _interests.toList(),
        geocodingId: primary.id,
        city: primary.city,
        country: primary.country,
        countryCode: primary.countryCode,
        latitude: primary.latitude,
        longitude: primary.longitude,
      );

      if (!mounted) return;
      setState(() => _creationStatus = 'Saving your places and itinerary');

      await _smartService.savePlan(
        tripId: createdId,
        activities: activities,
        placesToVisit: selected,
        privacyLevel: 'private',
      );

      await FirebaseFirestore.instance.collection('trips').doc(createdId).update({
        'destinations': [
          for (final destination in _destinations)
            {
              'city': destination.city,
              'country': destination.country,
              'countryCode': destination.countryCode,
              'latitude': destination.latitude,
              'longitude': destination.longitude,
            },
        ],
        'planningMethod': automatic ? 'automatic' : 'manual',
      });

      if (!mounted) return;
      final trip = Trip(
        id: createdId,
        userId: FirebaseAuth.instance.currentUser!.uid,
        destination: primary.displayName,
        startDate: _startDate!,
        endDate: _endDate!,
        travelers: _travelers,
        interests: _interests.toList(),
        geocodingId: primary.id,
        city: primary.city,
        country: primary.country,
        countryCode: primary.countryCode,
        latitude: primary.latitude,
        longitude: primary.longitude,
      );

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => TripDetailsScreen(trip: trip)),
      );
    } catch (error) {
      if (!mounted) return;

      if (createdId != null) {
        _showMessage(
          'Trip created, but some details could not be saved. '
          'Find it under My Trips.',
        );
        Navigator.pop(context, true);
        return;
      }

      setState(() {
        _creationError = error.toString();
        _isSaving = false;
        _step = 5;
      });
    }
  }

  Widget _gradientBackground(Widget child) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFD7EEE8),
            Color(0xFFEDF4E7),
            Color(0xFFF8F5EC),
            Color(0xFFE3F0EC),
          ],
          stops: [0, 0.36, 0.7, 1],
        ),
      ),
      child: child,
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 13, 20, 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: Colors.white.withValues(alpha: 0.9),
            child: IconButton(
              onPressed: _isSaving ? null : _previousStep,
              icon: const Icon(Icons.arrow_back_rounded, color: darkTeal),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ((_step + 1).clamp(1, 6)) / 6,
                backgroundColor: Colors.white.withValues(alpha: 0.65),
                color: darkTeal,
                minHeight: 5,
              ),
            ),
          ),
          const SizedBox(width: 5),
        ],
      ),
    );
  }

  Widget _title(String text, {String? description}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 36, 0, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: const TextStyle(
              color: darkTeal,
              fontSize: 32,
              height: 1.12,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.9,
            ),
          ),
          if (description != null) ...[
            const SizedBox(height: 15),
            Text(
              description,
              style: const TextStyle(
                color: muted,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cityImage(String? url, {double height = 230}) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: url == null
          ? Image.asset('assets/images/2.jpg', fit: BoxFit.cover)
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Image.asset('assets/images/2.jpg', fit: BoxFit.cover),
            ),
    );
  }

  Widget _selectedCityCard(Destination destination) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(18),
            ),
            child: Stack(
              children: [
                _cityImage(_cityPhoto(destination.city), height: 225),
                Positioned(
                  right: 12,
                  top: 12,
                  child: IconButton.filled(
                    tooltip: 'Remove destination',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: darkTeal,
                    ),
                    onPressed: () {
                      setState(() {
                        final wasPrimary = _destinations.isNotEmpty &&
                            identical(_destinations.first, destination);
                        _destinations.remove(destination);
                        _addingDestination = _destinations.isEmpty;
                        _loadedPlaceKey = null;
                        if (wasPrimary) {
                          _selectedPlaces.clear();
                          _recommendations.clear();
                          _imageUrls.clear();
                        }
                      });
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(
                  destination.city,
                  style: const TextStyle(
                    color: darkTeal,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  destination.country,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _destinationPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 25),
      children: [
        _title('Where are you\ntraveling?'),
        for (final destination in _destinations)
          _selectedCityCard(destination),
        if (_addingDestination) ...[
          DestinationSearchField(
            controller: _destinationController,
            decoration: InputDecoration(
              hintText: 'e.g. Paris, Tokyo, Rome',
              hintStyle: const TextStyle(color: Color(0xFF9AA7A3)),
              prefixIcon: const Icon(Icons.search_rounded, color: teal),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.75),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 19,
                horizontal: 18,
              ),
            ),
            onDestinationSelected: _addDestination,
          ),
          const SizedBox(height: 20),
          if (_findingPopular)
            const Center(child: CircularProgressIndicator()),
          for (final destination in _popular)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 7,
                vertical: 3,
              ),
              leading: Text(
                destination.$3,
                style: const TextStyle(fontSize: 24),
              ),
              title: Text(
                destination.$1,
                style: const TextStyle(
                  color: darkTeal,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onTap: _findingPopular
                  ? null
                  : () => _selectPopular(
                        destination.$1,
                        destination.$2,
                      ),
            ),
        ],
        if (_destinations.isNotEmpty && !_addingDestination)
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _addingDestination = true),
              icon: const Icon(Icons.add, color: teal),
              label: const Text('Add another destination'),
            ),
          ),
        if (_destinations.length > 1)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'All destinations will be saved. Automatic planning currently '
              'starts with your first destination.',
              style: TextStyle(fontSize: 12, color: muted),
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );
  }

  Widget _datesPage() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: _title('Select dates'),
        ),
        if (_startDate != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
            child: Row(
              children: [
                const Icon(Icons.calendar_month_outlined, color: teal),
                const SizedBox(width: 8),
                Text(
                  _endDate == null
                      ? 'Departure: ${_formatDate(_startDate!)}'
                      : '${_formatDate(_startDate!)} – '
                        '${_formatDate(_endDate!)}',
                  style: const TextStyle(
                    color: darkTeal,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: TripCreationCalendar(
            startDate: _startDate,
            endDate: _endDate,
            onDateSelected: _selectCalendarDate,
          ),
        ),
      ],
    );
  }

  Widget _travelersPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 30),
      children: [
        _title('Invite your\ntripmates',
            description:
                'Plan a trip with friends and keep everyone in one place.'),
        Container(
          padding: const EdgeInsets.all(23),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.75),
            border: Border.all(color: Colors.white, width: 2),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tripmates',
                style: TextStyle(
                  color: darkTeal,
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'How many people will be traveling, including you?',
                style: TextStyle(color: muted, height: 1.5),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  const Icon(Icons.people_outline_rounded,
                      color: teal, size: 26),
                  const Spacer(),
                  IconButton.outlined(
                    onPressed: _travelers > 1
                        ? () => setState(() => _travelers--)
                        : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      '$_travelers',
                      style: const TextStyle(
                        color: darkTeal,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    onPressed: _travelers < 20
                        ? () => setState(() => _travelers++)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 13),
              const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, color: teal),
                  SizedBox(width: 11),
                  Text(
                    'Private trip',
                    style: TextStyle(
                      color: darkTeal,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Only your account can manage this trip for now. '
                'Invitations and shared editing will be added with collaboration.',
                style: TextStyle(
                  color: muted,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preferencesPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
      children: [
        _title('Trip preferences'),
        const SizedBox(height: 70),
        const Text(
          'What should this trip be about?',
          style: TextStyle(
            color: darkTeal,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 13,
          children: [
            for (final item in _preferences)
              FilterChip(
                selected: _interests.contains(item.$3),
                showCheckmark: false,
                backgroundColor: Colors.white.withValues(alpha: 0.65),
                selectedColor: teal.withValues(alpha: 0.16),
                label: Text(
                  '${item.$1}  ${item.$2}',
                  style: const TextStyle(fontSize: 14),
                ),
                labelStyle: TextStyle(
                  color: darkTeal,
                  fontWeight: _interests.contains(item.$3)
                      ? FontWeight.w800
                      : FontWeight.w500,
                ),
                side: BorderSide(
                  color: _interests.contains(item.$3)
                      ? teal
                      : Colors.white,
                  width: 2,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 12,
                ),
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _interests.add(item.$3);
                    } else {
                      _interests.remove(item.$3);
                    }
                    _loadedPlaceKey = null;
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 32),
        const Text(
          'Choose as many as you like. We use these to recommend '
          'places for your itinerary.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.5),
        ),
      ],
    );
  }

  Widget _placeThumbnail(ExplorePlace place) {
    final url = _imageUrls[place.id] ?? place.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 82,
        height: 82,
        child: url.isEmpty
            ? const ColoredBox(
                color: Color(0xFFE0EEE9),
                child: Icon(Icons.place_outlined, color: teal, size: 30),
              )
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: Color(0xFFE0EEE9),
                  child: Icon(Icons.place_outlined, color: teal, size: 30),
                ),
              ),
      ),
    );
  }

  Widget _placesPage() {
    return Column(
      children: [
        _title(
          'Pick your own places',
          description:
              'Choose the attractions you want to visit. You can edit them later.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
          child: Row(
            children: [
              Text(
                '${_selectedPlaces.length} selected',
                style: const TextStyle(
                  color: darkTeal,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _recommendations.isEmpty
                    ? null
                    : _selectAllPlaces,
                child: const Text('Select all'),
              ),
            ],
          ),
        ),
        if (_loadingPlaces)
          const Expanded(
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_recommendations.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.travel_explore_rounded,
                        color: teal, size: 48),
                    const SizedBox(height: 14),
                    Text(
                      _placesError ?? 'No places available yet.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () {
                        setState(() => _loadedPlaceKey = null);
                        _loadRecommendations();
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 25),
              itemCount: _recommendations.length,
              itemBuilder: (context, index) {
                final place = _recommendations[index];
                final selected = _selectedPlaces.containsKey(place.id);

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.93),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      onTap: () => _togglePlace(place),
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.all(13),
                        child: Row(
                          children: [
                            _placeThumbnail(place),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    place.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: darkTeal,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    place.category,
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (place.address.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      place.address,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: selected ? teal : muted,
                              size: 27,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _itineraryChoicePage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 30),
      children: [
        _title(
          'Do you want a day-by-\nday itinerary?',
          description:
              'We will organize your selected places into a daily route. '
              'You can edit every stop afterward.',
        ),
        const SizedBox(height: 10),
        Container(
          height: 250,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: Colors.white.withValues(alpha: 0.76),
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.alt_route_rounded,
                  color: teal,
                  size: 95,
                ),
                SizedBox(height: 18),
                Text(
                  'Your places, organized by day',
                  style: TextStyle(
                    color: darkTeal,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SwitchListTile.adaptive(
          value: _includeMorePlaces,
          activeTrackColor: teal,
          title: const Text(
            'Add additional places to fill your days',
            style: TextStyle(color: darkTeal, fontSize: 14),
          ),
          subtitle: const Text(
            'Uses Geoapify places near your first destination',
            style: TextStyle(color: muted, fontSize: 11),
          ),
          onChanged: (value) {
            setState(() => _includeMorePlaces = value);
          },
        ),
        if (_destinations.length > 1)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Automatic scheduling currently plans the first destination. '
              'Other cities are saved with your trip for future editing.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ),
        if (_creationError != null) ...[
          const SizedBox(height: 18),
          Text(
            _creationError!,
            style: const TextStyle(color: Colors.redAccent),
          ),
        ],
      ],
    );
  }

  Widget _buildingPage() {
    return Padding(
      padding: const EdgeInsets.all(25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title('Building your\ndaily itinerary'),
          const SizedBox(height: 34),
          for (final item in [
            ('Creating your trip', Icons.luggage_outlined),
            ('Applying your preferences', Icons.tune_rounded),
            ('Mapping your places', Icons.map_outlined),
            ('Organizing daily routes', Icons.alt_route_rounded),
            ('Saving your itinerary', Icons.check_circle_outline_rounded),
          ])
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.84),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Icon(item.$2, color: teal, size: 26),
                  const SizedBox(width: 17),
                  Expanded(
                    child: Text(
                      item.$1,
                      style: const TextStyle(
                        color: darkTeal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          const Center(child: CircularProgressIndicator(color: teal)),
          const SizedBox(height: 17),
          Center(
            child: Text(
              _creationStatus,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _page() {
    switch (_step) {
      case 0:
        return _destinationPage();
      case 1:
        return _datesPage();
      case 2:
        return _travelersPage();
      case 3:
        return _preferencesPage();
      case 4:
        return _placesPage();
      case 5:
        return _itineraryChoicePage();
      default:
        return SingleChildScrollView(child: _buildingPage());
    }
  }

  Widget _footer() {
    if (_step == 6) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 15, 22, 18),
      decoration: const BoxDecoration(color: Colors.white),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSaving
                    ? null
                    : _step == 5
                        ? () => _createTrip(automatic: true)
                        : _nextStep,
                icon: _step == 5
                    ? const Icon(Icons.auto_awesome_rounded)
                    : const SizedBox.shrink(),
                label: Text(
                  _step == 4
                      ? 'Continue'
                      : _step == 5
                          ? 'Build daily itinerary for me'
                          : 'Continue',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(55),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            if (_step == 5) ...[
              const SizedBox(height: 11),
              TextButton(
                onPressed: () => _createTrip(automatic: false),
                child: const Text(
                  "I'll do it myself",
                  style: TextStyle(
                    color: darkTeal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: _gradientBackground(
        SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (_step != 6) _topBar(),
              Expanded(child: _page()),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }
}
