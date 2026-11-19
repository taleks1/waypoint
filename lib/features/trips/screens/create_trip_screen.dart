import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../../explore/widgets/live_place_preview.dart';
import '../models/trip.dart';
import '../models/ai_trip_preferences.dart';
import '../models/trip_pace.dart';
import '../models/trip_city_schedule.dart';
import '../services/ai_trip_planner_service.dart';
import '../services/popular_place_discovery.dart';
import '../services/trip_budget_settings_service.dart';
import '../services/trip_collaboration_service.dart';
import '../models/itinerary_activity.dart';
import '../services/destination_search_service.dart';
import '../services/ai_itinerary_service.dart';
import '../services/smart_itinerary_service.dart';
import '../services/trip_service.dart';
import '../widgets/destination_search_field.dart';
import '../widgets/destination_cover.dart';
import '../widgets/trip_creation_calendar.dart';
import '../widgets/trip_currency_picker.dart';
import '../widgets/trip_planning_illustration.dart';
import '../widgets/trip_pace_selector.dart';
import 'trip_details_screen.dart';

class CreateTripScreen extends StatefulWidget {
  const CreateTripScreen({
    super.key,
    this.aiPreferences,
    this.initialDestination,
    this.initialDestinations = const [],
  });

  final AiTripPreferences? aiPreferences;
  final Destination? initialDestination;
  final List<Destination> initialDestinations;

  @override
  State<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends State<CreateTripScreen> {
  static const teal = Color(0xFF087E8B);
  static const darkTeal = Color(0xFF16425B);
  static const cream = Color(0xFFF0F7FA);
  static const muted = Color(0xFF527487);

  final _destinationController = TextEditingController();
  final _budgetController = TextEditingController();
  final _inviteEmailController = TextEditingController();
  final _queuedInvitations = <({String email, String role})>[];
  String _inviteRole = 'edit';
  bool _inviteEmailInvalid = false;
  bool _prepareInvitationEmail = true;
  String _budgetCurrency = 'EUR';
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
  late final List<int> _baseWizardSteps;

  List<int> get _wizardSteps => [
    for (final step in _baseWizardSteps)
      if (step != 9 || _destinations.length > 1) step,
  ];
  List<int> _cityDays = [];
  bool _allocating = false;
  int _recommendationCity = 0;
  final _placesByCity = <String, List<ExplorePlace>>{};
  int _travelers = 1;
  TripPace _pace = TripPace.balanced;
  bool _addingDestination = true;
  bool _budgetInvalid = false;
  bool _findingPopular = false;
  bool _loadingPlaces = false;
  bool _includeMorePlaces = true;
  bool _isSaving = false;
  bool _automaticPlanning = true;
  bool _creationOffline = false;
  final _completedCityPlans = <int, List<ItineraryActivity>>{};
  int _creationPhase = 0;
  String? _placesError;
  String? _creationError;
  String _creationStatus = '';
  String? _loadedPlaceKey;
  List<ExplorePlace> _recommendations = [];
  final Map<String, int> _popularCounts = {};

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
    ('☕', 'Cafés & coffee', 'Cafes'),
    ('📸', 'Photo spots', 'Photography'),
    ('🎢', 'Fun & activities', 'Entertainment'),
  ];

  @override
  void initState() {
    super.initState();
    final preferences = widget.aiPreferences;
    final destination = widget.initialDestination;
    if (widget.initialDestinations.isNotEmpty) {
      _destinations.addAll(widget.initialDestinations);
      _addingDestination =
          widget.initialDestinations.length <
          (preferences?.requestedDestinations.length ?? 0);
    } else if (destination != null) {
      _destinations.add(destination);
      _addingDestination = false;
    } else if (preferences?.destination != null) {
      _destinationController.text = preferences!.destination!;
    }
    if (preferences != null) {
      _startDate = preferences.startDate;
      _endDate = preferences.endDate;
      _travelers = preferences.travelers ?? 1;
      _pace = TripPace.fromName(preferences.travelStyle);
      _interests.addAll(preferences.interests);
      if (preferences.budget != null && preferences.currency != null) {
        _budgetController.text = preferences.budget!.toString();
        _budgetCurrency = preferences.currency!;
      }
    }
    final steps =
        preferences?.remainingWizardSteps(
          destinationResolved: destination != null,
        ) ??
        [0, 1, 2, 3, 7, 8, 4, 5];
    _baseWizardSteps = [
      for (final step in steps) ...[if (step == 4) 9, step],
    ];
    _step = _wizardSteps.first;
    if (_step == 4) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _step == 4) {
          _loadRecommendations();
        }
      });
    }
  }

  @override
  void dispose() {
    _destinationController.dispose();
    _budgetController.dispose();
    _inviteEmailController.dispose();
    _destinationService.dispose();
    _exploreService.dispose();
    super.dispose();
  }

  int get _tripDays {
    if (_startDate == null || _endDate == null) return 1;
    final start = _startDate!;
    final end = _endDate!;
    return AiTripPreferences.daysBetween(start, end);
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }

  void _addDestination(Destination destination) {
    if (_destinations.length >= TripCitySchedule.maxCities) {
      _showMessage('Choose up to five destinations.');
      return;
    }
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
      _cityDays = [];
      _placesByCity.clear();
      _selectedPlaces.clear();
      _recommendationCity = 0;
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
        (destination) => destination.city.toLowerCase() == city.toLowerCase(),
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

  int? get _fixedDuration => widget.aiPreferences?.durationDays;

  bool get _datesMatchDuration =>
      _startDate != null &&
      _endDate != null &&
      (_fixedDuration == null || _tripDays == _fixedDuration);

  void _selectCalendarDate(DateTime date) {
    setState(() {
      final days = _fixedDuration;
      if (days != null) {
        _startDate = date;
        _endDate = AiTripPreferences.endForDuration(date, days);
      } else if (_startDate == null ||
          _endDate != null ||
          date.isBefore(_startDate!)) {
        _startDate = date;
        _endDate = null;
      } else {
        _endDate = date;
      }
    });
  }

  double? get _budgetAmount =>
      double.tryParse(_budgetController.text.trim().replaceAll(',', '.'));

  bool get _validBudget {
    if (_budgetController.text.trim().isEmpty) return true;
    final amount = _budgetAmount;
    return amount != null &&
        amount.isFinite &&
        amount > 0 &&
        amount <= 10000000;
  }

  bool _queueInviteEmail({bool showError = true}) {
    final email = _inviteEmailController.text.trim().toLowerCase();
    if (email.isEmpty) return true;
    final valid =
        email.length <= 254 &&
        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email) &&
        email != FirebaseAuth.instance.currentUser?.email?.toLowerCase() &&
        !_queuedInvitations.any((entry) => entry.email == email) &&
        _queuedInvitations.length < 19;
    if (!valid) {
      setState(() => _inviteEmailInvalid = true);
      if (showError) _showMessage('Enter a valid, new email address.');
      return false;
    }
    setState(() {
      _queuedInvitations.add((email: email, role: _inviteRole));
      _inviteEmailController.clear();
      _inviteEmailInvalid = false;
      if (_travelers < _queuedInvitations.length + 1) {
        _travelers = _queuedInvitations.length + 1;
      }
    });
    return true;
  }

  Future<int> _sendQueuedInvitations(String tripId) async {
    if (_queuedInvitations.isEmpty) return 0;
    final service = TripCollaborationService();
    var failures = 0;
    for (final invite in _queuedInvitations) {
      try {
        await service.request(
          'invite',
          tripId: tripId,
          email: invite.email,
          role: invite.role,
        );
      } catch (_) {
        // Trip creation succeeds independently of invitations.
        failures++;
      }
    }
    return failures;
  }

  Future<void> _openInvitationEmailDraft(String tripTitle) async {
    if (!_prepareInvitationEmail || _queuedInvitations.isEmpty) return;
    final emails = _queuedInvitations.map((item) => item.email).join(',');
    final subject = Uri.encodeComponent('Join my Waypoint trip');
    final body = Uri.encodeComponent(
      'You are invited to join $tripTitle on Waypoint. '
      'Sign in with the email address this message was sent to, '
      'then open My Trips → Invitations to accept.',
    );
    final bcc = Uri.encodeComponent(emails);
    final uri = Uri(
      scheme: 'mailto',
      query: 'bcc=$bcc&subject=$subject&body=$body',
    );
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (mounted) {
          _showMessage(
            'Invitations created. Open Tripmates to send an email reminder.',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Invitations created. Open Tripmates to send an email reminder.',
        );
      }
    }
  }

  void _nextStep() {
    if (_step == 2 && !_queueInviteEmail()) return;
    if (_step == 8 && !_validBudget) {
      setState(() => _budgetInvalid = true);
      _showMessage('Enter a valid budget or leave the amount empty.');
      return;
    }
    if (_step == 0 && _destinations.isEmpty) {
      _showMessage('Select at least one destination.');
      return;
    }
    if (_step == 1 && !_datesMatchDuration) {
      _showMessage(
        _fixedDuration == null
            ? 'Select your departure and return dates.'
            : 'Choose dates for exactly $_fixedDuration days.',
      );
      return;
    }
    if (_step == 4 &&
        (_selectedPlaces.length > _placeLimit || !_validCitySelections)) {
      _showMessage(
        _destinations.length > 1
            ? 'Remove extra selected places in each city to match its allocated days.'
            : 'Remove some places to match your travel pace (up to $_placeLimit).',
      );
      return;
    }
    if (_step == 9 &&
        !TripCitySchedule.valid(_cityDays, _destinations.length, _tripDays)) {
      _showMessage('Allocate exactly $_tripDays days, at least one per city.');
      return;
    }
    final current = _wizardSteps.indexOf(_step);
    if (current < 0 || current == _wizardSteps.length - 1) return;

    setState(() {
      _step = _wizardSteps[current + 1];
      if (_step == 9 &&
          _tripDays >= _destinations.length &&
          !TripCitySchedule.valid(_cityDays, _destinations.length, _tripDays)) {
        _cityDays = TripCitySchedule.balanced(_destinations.length, _tripDays);
      }
    });

    if (_step == 4) {
      _loadRecommendations();
    }
  }

  void _previousStep() {
    if (_isSaving || _allocating || _loadingPlaces) return;
    final current = _wizardSteps.indexOf(_step);
    if (current <= 0) {
      Navigator.pop(context);
      return;
    }
    setState(() => _step = _wizardSteps[current - 1]);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadRecommendations() async {
    if (_destinations.isEmpty || _loadingPlaces) return;

    final cities = List<Destination>.of(_destinations);
    final sortedInterests = _interests.toList()..sort();
    final previouslySelected = {
      for (var i = 0; i < _destinations.length; i++)
        TripCitySchedule.key(_destinations[i]): _citySelected(i),
    };
    final key =
        '${cities.map(TripCitySchedule.key).join(';')}:${sortedInterests.join(',')}';
    if (_loadedPlaceKey == key) return;

    setState(() {
      _loadingPlaces = true;
      _placesError = null;
      _recommendations = [];
    });

    try {
      final popularCounts = <String, int>{};
      Future<List<ExplorePlace>> loadCity(Destination city) async {
        Future<List<ExplorePlace>> places(
          ExplorePlaceCategory category, {
          AttractionFilter filter = AttractionFilter.all,
          List<String>? categories,
          String? label,
        }) => _exploreService.getPlaces(
          latitude: city.latitude,
          longitude: city.longitude,
          category: category,
          attractionFilter: filter,
          overrideCategories: categories,
          displayCategory: label,
          strictLocation: city.countryCode.isNotEmpty,
          expectedCountryCode: city.countryCode,
          prioritizeQuality: true,
        );
        final requests = <Future<List<ExplorePlace>>>[
          if (_interests.contains('History')) ...[
            places(
              ExplorePlaceCategory.attractions,
              filter: AttractionFilter.historical,
            ),
            places(
              ExplorePlaceCategory.attractions,
              categories: ['tourism.sights', 'tourism.attraction'],
              label: 'Historical Sights',
            ),
          ],
          if (_interests.contains('Food'))
            places(ExplorePlaceCategory.restaurants),
          if (_interests.contains('Museums') || _interests.contains('Art'))
            places(
              ExplorePlaceCategory.attractions,
              filter: AttractionFilter.museums,
            ),
          if (_interests.contains('Nightlife')) ...[
            places(ExplorePlaceCategory.bars),
            places(ExplorePlaceCategory.nightclubs),
          ],
          if (_interests.contains('Nature'))
            places(
              ExplorePlaceCategory.attractions,
              filter: AttractionFilter.nature,
            ),
          if (_interests.contains('Shopping'))
            places(
              ExplorePlaceCategory.attractions,
              categories: ['commercial.shopping_mall'],
              label: 'Shopping',
            ),
          if (_interests.contains('Beaches'))
            places(
              ExplorePlaceCategory.attractions,
              categories: ['beach'],
              label: 'Beach',
            ),
          if (_interests.contains('Cafes')) places(ExplorePlaceCategory.cafes),
          if (_interests.contains('Photography'))
            places(
              ExplorePlaceCategory.attractions,
              filter: AttractionFilter.photoSpots,
            ),
          if (_interests.contains('Entertainment'))
            places(
              ExplorePlaceCategory.attractions,
              filter: AttractionFilter.entertainment,
            ),
          if (_interests.isEmpty) places(ExplorePlaceCategory.attractions),
        ];

        final popular = PopularPlaceDiscovery().find(
          service: _exploreService,
          city: city.city,
          country: city.country,
          countryCode: city.countryCode,
          latitude: city.latitude,
          longitude: city.longitude,
          interests: sortedInterests,
        );
        final results = await Future.wait(
          requests.map((request) async {
            try {
              return await request;
            } catch (_) {
              return <ExplorePlace>[];
            }
          }),
        );
        final unique = <String, ExplorePlace>{};
        for (var index = 0; index < 80 && unique.length < 60; index++) {
          for (final group in results) {
            if (index < group.length) {
              final place = group[index];
              unique.putIfAbsent(place.id, () => place);
            }
          }
        }

        final preferred = await popular;
        popularCounts[TripCitySchedule.key(city)] = preferred.length;
        return PopularPlaceDiscovery.merge(
          preferred,
          unique.values.toList(),
        ).take(60).toList();
      }

      final loaded = <String, List<ExplorePlace>>{};
      final seen = <String>{};
      for (final city in cities) {
        final results = await loadCity(city);
        if (!mounted) return;
        final cityKey = TripCitySchedule.key(city);
        loaded[cityKey] = [
          ...results,
          ...?previouslySelected[cityKey],
        ].where((place) => seen.add(place.id)).toList();
      }
      if (!mounted) return;
      if (cities.map(TripCitySchedule.key).join(';') !=
          _destinations.map(TripCitySchedule.key).join(';')) {
        return;
      }
      setState(() {
        _placesByCity
          ..clear()
          ..addAll(loaded);
        _popularCounts
          ..clear()
          ..addAll(popularCounts);
        _recommendationCity = 0;
        _recommendations = loaded[TripCitySchedule.key(cities.first)] ?? [];
        _placesError = _recommendations.isEmpty
            ? 'No places found. Check your Geoapify key or try another city.'
            : null;
        _loadedPlaceKey = key;
        // Keep the traveler's selected places when refreshing.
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

  int _cityLimit(int index) => _pace.placeLimit(
    _destinations.length > 1 && _cityDays.length == _destinations.length
        ? _cityDays[index]
        : _tripDays,
  );

  int get _placeLimit => _destinations.length <= 1
      ? _pace.placeLimit(_tripDays)
      : List.generate(
          _destinations.length,
          _cityLimit,
        ).fold<int>(0, (a, b) => a + b);

  List<ExplorePlace> _cityPlaces(int index) =>
      _placesByCity[TripCitySchedule.key(_destinations[index])] ?? [];

  List<ExplorePlace> _citySelected(int index) {
    final ids = _cityPlaces(index).map((place) => place.id).toSet();
    return _selectedPlaces.values
        .where((place) => ids.contains(place.id))
        .toList();
  }

  bool get _validCitySelections =>
      _destinations.length <= 1 ||
      List.generate(
        _destinations.length,
        (i) => _citySelected(i).length <= _cityLimit(i),
      ).every((valid) => valid);

  void _chooseRecommendationCity(int index) {
    setState(() {
      _recommendationCity = index;
      _recommendations = _cityPlaces(index);
      _placesError = _recommendations.isEmpty
          ? 'No places found in this city.'
          : null;
    });
    for (final place in _recommendations.take(8)) {
      _loadPreviewImage(place);
    }
  }

  // Keep explicitly selected stops visible when changing the pace so the
  // traveler can deselect them rather than losing them silently.
  List<ExplorePlace> get _visibleRecommendations {
    // Keep the provider order stable: checking a place only changes its checkmark.
    final selectionLimit = _cityLimit(_recommendationCity);
    final limit = selectionLimit < 24 ? 24 : selectionLimit;
    final selected = _destinations.length <= 1
        ? _selectedPlaces.values.toList()
        : _citySelected(_recommendationCity);
    final visible = <String, ExplorePlace>{};
    for (var i = 0; i < _recommendations.length; i++) {
      final place = _recommendations[i];
      if (i < limit || _selectedPlaces.containsKey(place.id)) {
        visible.putIfAbsent(place.id, () => place);
      }
    }
    for (final place in selected) {
      visible.putIfAbsent(place.id, () => place);
    }
    return visible.values.toList();
  }

  void _togglePlace(ExplorePlace place) {
    if (_selectedPlaces.containsKey(place.id)) {
      setState(() => _selectedPlaces.remove(place.id));
      return;
    }

    final cap = _cityLimit(_recommendationCity);
    final count = _destinations.length <= 1
        ? _selectedPlaces.length
        : _citySelected(_recommendationCity).length;
    if (count >= cap) {
      _showMessage('Select up to $cap places for this trip.');
      return;
    }

    setState(() => _selectedPlaces[place.id] = place);
    _loadPreviewImage(place);
  }

  void _selectAllPlaces() {
    final cap = _cityLimit(_recommendationCity);
    setState(() {
      for (final place in _visibleRecommendations) {
        if ((_destinations.length <= 1
                ? _selectedPlaces.length
                : _citySelected(_recommendationCity).length) >=
            cap)
          break;
        _selectedPlaces[place.id] = place;
      }
    });
  }

  Future<void> _createTrip({
    required bool automatic,
    bool offline = false,
    bool resume = false,
  }) async {
    if (_isSaving || _destinations.isEmpty || !_datesMatchDuration) {
      if (!_isSaving && !_datesMatchDuration) {
        _showMessage('Select valid dates before creating your trip.');
      }
      return;
    }

    if (_destinations.length > 1 &&
        !TripCitySchedule.valid(_cityDays, _destinations.length, _tripDays)) {
      _showMessage('Allocate all trip days before creating your trip.');
      return;
    }
    if (!_validCitySelections) {
      _showMessage('Remove excess selected places for each city.');
      return;
    }
    if (!_validBudget) {
      setState(() => _budgetInvalid = true);
      _showMessage('Enter a valid budget or leave the amount empty.');
      return;
    }

    if (!resume) _completedCityPlans.clear();
    setState(() {
      _isSaving = true;
      _automaticPlanning = automatic;
      _creationOffline = offline;
      _creationPhase = 0;
      _creationError = null;
      _creationStatus = automatic
          ? (offline
                ? 'Organizing places by distance and day'
                : 'AI is building your daily itinerary')
          : 'Preparing your trip';
      _step = 6;
    });

    String? createdId;
    bool budgetSaved = false;
    final budget = _budgetAmount;
    final currency = _budgetCurrency;
    String? planningCity;

    try {
      final primary = _destinations.first;
      final selected = _selectedPlaces.values.map(_withImage).toList();
      final schedule = _destinations.length > 1
          ? TripCitySchedule.create(_destinations, _cityDays, _tripDays)
          : null;
      final activities = <ItineraryActivity>[];
      if (automatic) {
        for (var i = 0; i < _destinations.length; i++) {
          final city = _destinations[i];
          planningCity = city.displayName;
          final completed = _completedCityPlans[i];
          if (completed != null) {
            activities.addAll(completed);
            continue;
          }
          final start = schedule == null
              ? _startDate!
              : TripCitySchedule.dateFor(_startDate!, schedule.firstDay(i));
          final end = schedule == null
              ? _endDate!
              : TripCitySchedule.dateFor(_startDate!, schedule.lastDay(i));
          final chosen = schedule == null
              ? selected
              : _citySelected(i).map(_withImage).toList();
          final recommended = schedule == null
              ? _recommendations.map(_withImage).toList()
              : _cityPlaces(i).map(_withImage).toList();
          if (chosen.isEmpty && !_includeMorePlaces) {
            _completedCityPlans[i] = [];
            continue;
          }
          if (chosen.isEmpty && recommended.isEmpty) {
            throw StateError(
              'No places found in ${city.city}. Retry recommendations or create a manual trip.',
            );
          }
          if (!mounted) return;
          setState(
            () => _creationStatus =
                'Planning ${city.city} (${i + 1}/${_destinations.length})',
          );
          final cityPlan = offline
              ? _smartService.buildPlan(
                  startDate: start,
                  endDate: end,
                  latitude: city.latitude,
                  longitude: city.longitude,
                  selectedPlaces: chosen,
                  recommendations: recommended,
                  addRecommendedPlaces: _includeMorePlaces,
                  pace: _pace,
                )
              : await AiItineraryService().generate(
                  destination: city.displayName,
                  startDate: start,
                  endDate: end,
                  travelers: _travelers,
                  interests: _interests.toList(),
                  pace: _pace,
                  selectedPlaces: chosen,
                  recommendations: recommended,
                  addRecommendedPlaces: _includeMorePlaces,
                  budget: budget == null || schedule == null
                      ? budget
                      : budget * schedule.days[i] / _tripDays,
                  currency: currency,
                );
          if (!mounted) return;
          _completedCityPlans[i] = cityPlan;
          activities.addAll(cityPlan);
        }
      }
      planningCity = null;

      if (!mounted) return;
      setState(() {
        _creationPhase = 1;
        _creationStatus = 'Creating your trip';
      });

      createdId = await _tripService.createTrip(
        destination: primary.displayName,
        destinations: List.of(_destinations),
        citySchedule: schedule,
        startDate: _startDate!,
        endDate: _endDate!,
        travelers: _travelers,
        interests: _interests.toList(),
        travelStyle: _pace.name,
        geocodingId: primary.id,
        city: primary.city,
        country: primary.country,
        countryCode: primary.countryCode,
        latitude: primary.latitude,
        longitude: primary.longitude,
      );

      // Persist the budget first, after the parent exists, so a failure
      // saving the itinerary cannot silently discard the target.
      if (budget != null) {
        await TripBudgetSettingsService().setInitialTarget(
          createdId,
          amount: budget,
          currency: currency,
        );
        budgetSaved = true;
      }

      if (!mounted) return;
      setState(() {
        _creationPhase = 2;
        _creationStatus = automatic
            ? 'Saving your places and itinerary'
            : 'Saving your selected places';
      });

      await _smartService.savePlan(
        tripId: createdId,
        activities: activities,
        placesToVisit: selected,
        privacyLevel: 'private',
      );

      await FirebaseFirestore.instance
          .collection('trips')
          .doc(createdId)
          .update({
            'planningMethod': automatic ? 'automatic' : 'manual',
            if (automatic) 'itineraryGenerator': offline ? 'local' : 'AI',
          });

      if (mounted) {
        setState(() => _creationStatus = 'Preparing tripmate invitations');
      }
      final invitationFailures = await _sendQueuedInvitations(createdId);
      if (!mounted) return;
      if (invitationFailures > 0) {
        _showMessage(
          '$invitationFailures invitation(s) could not be created. '
          'Retry from Tripmates after opening your trip.',
        );
      }
      if (invitationFailures < _queuedInvitations.length) {
        await _openInvitationEmailDraft(primary.displayName);
        if (!mounted) return;
      }
      final trip = Trip(
        id: createdId,
        userId: FirebaseAuth.instance.currentUser!.uid,
        destination: primary.displayName,
        destinations: List.of(_destinations),
        citySchedule: schedule,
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
          budget != null && !budgetSaved
              ? 'Trip created, but its budget could not be saved. Open Budget in My Trips to set it.'
              : 'Trip created, but some details could not be saved. Find it under My Trips.',
        );
        Navigator.pop(context, true);
        return;
      }

      setState(() {
        final message = error is StateError ? error.message : error.toString();
        _creationError = planningCity == null
            ? message
            : '$planningCity: $message';
        _isSaving = false;
        // Stay on the progress screen; retry only unfinished cities.
        _step = 6;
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
                value: (_wizardSteps.indexOf(_step) + 1) / _wizardSteps.length,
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
              style: const TextStyle(color: muted, fontSize: 14, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }

  void _moveCity(Destination destination, int offset) {
    final index = _destinations.indexOf(destination);
    final next = index + offset;
    if (index < 0 || next < 0 || next >= _destinations.length) return;
    setState(() {
      _destinations.removeAt(index);
      _destinations.insert(next, destination);
      _cityDays = [];
      _loadedPlaceKey = null;
      _recommendationCity = 0;
    });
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
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            child: Stack(
              children: [
                SizedBox(
                  height: 225,
                  width: double.infinity,
                  child: DestinationCover(destination: destination),
                ),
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
                        _destinations.remove(destination);
                        _addingDestination = _destinations.isEmpty;
                        _loadedPlaceKey = null;
                        _cityDays = [];
                        _recommendationCity = 0;
                        _placesByCity.clear();
                        _selectedPlaces.clear();
                        _recommendations.clear();
                        _imageUrls.clear();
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
                if (_destinations.length > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Move earlier',
                        onPressed: _destinations.first == destination
                            ? null
                            : () => _moveCity(destination, -1),
                        icon: const Icon(
                          Icons.arrow_upward_rounded,
                          color: teal,
                        ),
                      ),
                      Text(
                        'Stop ${_destinations.indexOf(destination) + 1}',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                      IconButton(
                        tooltip: 'Move later',
                        onPressed: _destinations.last == destination
                            ? null
                            : () => _moveCity(destination, 1),
                        icon: const Icon(
                          Icons.arrow_downward_rounded,
                          color: teal,
                        ),
                      ),
                    ],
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
        if ((widget.aiPreferences?.requestedDestinations.length ?? 0) > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Confirm the requested cities in travel order: ${widget.aiPreferences!.requestedDestinations.join(' → ')}',
              style: const TextStyle(color: muted),
            ),
          ),
        for (final destination in _destinations) _selectedCityCard(destination),
        if (_addingDestination) ...[
          DestinationSearchField(
            controller: _destinationController,
            decoration: InputDecoration(
              labelText: 'Destination *',
              hintStyle: const TextStyle(color: Color(0xFF91A8B3)),
              prefixIcon: const Icon(Icons.search_rounded, color: teal),
              filled: false,
              fillColor: Colors.white.withValues(alpha: 0.75),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 19,
                horizontal: 18,
              ),
            ),
            onDestinationSelected: _addDestination,
          ),
          const SizedBox(height: 20),
          if (_findingPopular) const Center(child: CircularProgressIndicator()),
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
                  : () => _selectPopular(destination.$1, destination.$2),
            ),
        ],
        if (_destinations.isNotEmpty &&
            !_addingDestination &&
            _destinations.length < TripCitySchedule.maxCities)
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
              'Next, allocate your days to each destination in this order.',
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
          child: _title(
            'Select dates',
            description: _fixedDuration == null
                ? null
                : 'Your AI plan is for $_fixedDuration days. '
                      'Choose the departure date and we will select the return date automatically.',
          ),
        ),
        if (_startDate != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
            child: Row(
              children: [
                const Icon(Icons.calendar_month_outlined, color: teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _endDate == null
                        ? 'Departure: ${_formatDate(_startDate!)}'
                        : '${_formatDate(_startDate!)} – '
                              '${_formatDate(_endDate!)} · $_tripDays days',
                    style: const TextStyle(
                      color: darkTeal,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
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
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
      children: [
        _title(
          'Travel better together',
          description:
              'Choose your group size and invite your tripmates in one place.',
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xFFDCE8ED)),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE7F4F6),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.group_outlined,
                      color: teal,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Travelers',
                          style: TextStyle(
                            color: darkTeal,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Including you',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('create-trip-travelers-minus'),
                    tooltip: 'Fewer travelers',
                    onPressed: _travelers > _queuedInvitations.length + 1
                        ? () => setState(() => _travelers--)
                        : null,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    padding: EdgeInsets.zero,
                    iconSize: 17,
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 37,
                    child: Text(
                      '$_travelers',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: darkTeal,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('create-trip-travelers-plus'),
                    tooltip: 'More travelers',
                    onPressed: _travelers < 20
                        ? () => setState(() => _travelers++)
                        : null,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    padding: EdgeInsets.zero,
                    iconSize: 17,
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFDCE8ED)),
              const SizedBox(height: 17),
              const Row(
                children: [
                  Icon(Icons.mail_outline_rounded, color: teal, size: 19),
                  SizedBox(width: 8),
                  Text(
                    'Invite tripmates',
                    style: TextStyle(
                      color: darkTeal,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Add the email connected to their Waypoint account. '
                'Invitations will be created when your trip is saved.',
                style: TextStyle(color: muted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('create-trip-invite-email'),
                      controller: _inviteEmailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _queueInviteEmail(),
                      onChanged: (_) {
                        if (_inviteEmailInvalid) {
                          setState(() => _inviteEmailInvalid = false);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Email address',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        isDense: true,
                        contentPadding: const EdgeInsets.fromLTRB(0, 14, 0, 5),
                        border: UnderlineInputBorder(),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(
                            color: _inviteEmailInvalid
                                ? const Color(0xFFD83232)
                                : const Color(0xFFDCE8ED),
                            width: _inviteEmailInvalid ? 1.6 : 1,
                          ),
                        ),
                        errorText: _inviteEmailInvalid
                            ? 'Enter a valid, new email'
                            : null,
                        focusedBorder: UnderlineInputBorder(
                          borderSide: const BorderSide(color: teal, width: 1.4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  FilledButton(
                    onPressed: () => _queueInviteEmail(),
                    style: FilledButton.styleFrom(
                      backgroundColor: teal,
                      minimumSize: const Size(0, 43),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  const Text(
                    'Trip access',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  ChoiceChip(
                    label: const Text('Can edit'),
                    selected: _inviteRole == 'edit',
                    onSelected: (_) => setState(() => _inviteRole = 'edit'),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    selectedColor: const Color(0xFFDCEFF1),
                    labelStyle: const TextStyle(fontSize: 11),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('View only'),
                    selected: _inviteRole == 'view',
                    onSelected: (_) => setState(() => _inviteRole = 'view'),
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    selectedColor: const Color(0xFFDCEFF1),
                    labelStyle: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
              if (_queuedInvitations.isNotEmpty) ...[
                const SizedBox(height: 13),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final invite in _queuedInvitations)
                      InputChip(
                        label: Text(
                          invite.email,
                          style: const TextStyle(fontSize: 11),
                        ),
                        tooltip: invite.role == 'edit'
                            ? 'Can edit the trip'
                            : 'View only',
                        visualDensity: VisualDensity.compact,
                        backgroundColor: const Color(0xFFF0F7FA),
                        side: const BorderSide(color: Color(0xFFDCE8ED)),
                        onDeleted: () =>
                            setState(() => _queuedInvitations.remove(invite)),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeTrackColor: teal,
                  value: _prepareInvitationEmail,
                  onChanged: (value) =>
                      setState(() => _prepareInvitationEmail = value),
                  title: const Text(
                    'Prepare invitation email',
                    style: TextStyle(
                      color: darkTeal,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Open your email app after creating the trip. '
                    'You choose when to send it.',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ),
              ],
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
        _title(
          'Trip preferences',
          description: 'Make this trip yours. Choose the things you love and we’ll find places that match.',
        ),
        const Text(
          'What are you interested in?',
          style: TextStyle(
            color: darkTeal,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 9,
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
                  color: _interests.contains(item.$3) ? teal : Colors.white,
                  width: 2,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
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
        const SizedBox(height: 20),
        Text(
          '${_interests.length} selected',
          style: const TextStyle(color: teal, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'Choose as many as you like. We use these to recommend '
          'places for your itinerary.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.5),
        ),
      ],
    );
  }

  Widget _pacePage() => ListView(
    padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
    children: [
      _title(
        'Choose your travel pace',
        description: 'How many places would you like to visit each day?',
      ),
      TripPaceSelector(
        pace: _pace,
        onChanged: (selected) {
          if (_pace == selected) {
            return;
          }
          setState(() => _pace = selected);
        },
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, color: muted, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Up to $_placeLimit places for your $_tripDays-day trip. '
              'This is a planning target, and you can adjust each day later.',
              style: const TextStyle(color: muted, fontSize: 12, height: 1.5),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _budgetPage() => ListView(
    padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
    children: [
      _title(
        'Set your trip budget',
        description: 'Keep your group spending organized in one place.',
      ),
      TextField(
        controller: _budgetController,
        onChanged: (_) {
          if (_budgetInvalid) {
            setState(() => _budgetInvalid = false);
          }
        },
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Total budget',
          errorText: _budgetInvalid
              ? 'Enter a positive amount or leave blank.'
              : null,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          filled: false,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(0, 14, 0, 5),
          border: UnderlineInputBorder(),
          errorBorder: UnderlineInputBorder(
            borderSide: const BorderSide(color: Color(0xFFD83232)),
          ),
        ),
      ),
      const SizedBox(height: 20),
      TripCurrencyField(
        currency: _budgetCurrency,
        onTap: () async {
          final code = await showTripCurrencyPicker(context, _budgetCurrency);
          if (mounted && code != null) {
            setState(() => _budgetCurrency = code);
          }
        },
      ),
      const SizedBox(height: 18),
      const Text(
        'Your budget will be saved in the Budget tab. AI will use it as a preference, '
        'but actual prices are not verified.',
        style: TextStyle(color: muted, height: 1.5),
      ),
    ],
  );

  Widget _placeThumbnail(
    ExplorePlace place,
    Future<Map<String, dynamic>?>? details,
  ) => LivePlacePreview(
    details: details,
    fallbackUrl: _imageUrls[place.id] ?? place.imageUrl,
    fallbackImage: () => _exploreService.getPlaceImage(place.id),
    width: 88,
    height: 88,
  );

  Future<void> _suggestCityDays() async {
    if (_allocating || _tripDays < _destinations.length) return;
    setState(() => _allocating = true);
    try {
      final days = await AiTripPlannerService().suggestCityDays(
        cities: List.of(_destinations),
        totalDays: _tripDays,
        interests: _interests.toList(),
        pace: _pace.name,
      );
      if (mounted &&
          _step == 9 &&
          TripCitySchedule.valid(days, _destinations.length, _tripDays)) {
        setState(() => _cityDays = days);
      }
    } catch (_) {
      if (mounted)
        _showMessage('Could not get AI days. Adjust your allocation manually.');
    } finally {
      if (mounted) setState(() => _allocating = false);
    }
  }

  Widget _cityDaysPage() {
    final total = _cityDays.fold<int>(0, (a, b) => a + b);
    final enough = _tripDays >= _destinations.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
      children: [
        _title(
          'Time in each city',
          description: 'Allocate all $_tripDays days in travel order.',
        ),
        if (!enough)
          const Text(
            'You need at least one day per city. Go back and change your dates or destinations.',
            style: TextStyle(color: Colors.redAccent),
          )
        else ...[
          Text(
            '$total / $_tripDays days allocated',
            style: const TextStyle(color: teal, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _destinations.length; i++)
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _destinations[i].city,
                            style: const TextStyle(
                              color: darkTeal,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _destinations[i].country,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton.outlined(
                      onPressed: _allocating || _cityDays[i] <= 1
                          ? null
                          : () => setState(() => _cityDays[i]--),
                      icon: const Icon(Icons.remove),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '${_cityDays[i]}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton.outlined(
                      onPressed: _allocating || total >= _tripDays
                          ? null
                          : () => setState(() => _cityDays[i]++),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
            ),
          if (AiTripPlannerService.isConfigured)
            TextButton.icon(
              onPressed: _allocating ? null : _suggestCityDays,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(_allocating ? 'Preparing…' : 'Suggest days with AI'),
            ),
          TextButton(
            onPressed: _allocating
                ? null
                : () => setState(
                    () => _cityDays = TripCitySchedule.balanced(
                      _destinations.length,
                      _tripDays,
                    ),
                  ),
            child: const Text('Distribute evenly'),
          ),
          const Text(
            'Travel days are included in these stays. Transport and bookings are not created automatically.',
            style: TextStyle(color: muted, fontSize: 12, height: 1.4),
          ),
        ],
      ],
    );
  }

  Widget _placesPage() {
    final recommendations = _visibleRecommendations;
    final popularCount = _destinations.isEmpty
        ? 0
        : _popularCounts[TripCitySchedule.key(
                _destinations[_recommendationCity],
              )] ??
              0;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _title(
              'Pick your own places',
              description:
                  '${_pace.label} pace · Up to $_placeLimit places. Choose the stops you love.',
            ),
          ),
        ),
        if (_destinations.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < _destinations.length; i++)
                  ChoiceChip(
                    label: Text(_destinations[i].city),
                    selected: _recommendationCity == i,
                    onSelected: _loadingPlaces
                        ? null
                        : (_) => _chooseRecommendationCity(i),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
          child: Row(
            children: [
              Text(
                _destinations.length <= 1
                    ? '${_selectedPlaces.length} / $_placeLimit selected'
                    : '${_citySelected(_recommendationCity).length} / ${_cityLimit(_recommendationCity)} in ${_destinations[_recommendationCity].city}',
                style: const TextStyle(
                  color: darkTeal,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: recommendations.isEmpty ? null : _selectAllPlaces,
                child: const Text('Select all'),
              ),
            ],
          ),
        ),
        if (!_loadingPlaces &&
            recommendations.isNotEmpty &&
            popularCount == 0 &&
            AiTripPlannerService.isConfigured)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Top picks could not be verified. Showing nearby places instead.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => _loadedPlaceKey = null);
                    _loadRecommendations();
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        if (_loadingPlaces)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (recommendations.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.travel_explore_rounded,
                      color: teal,
                      size: 48,
                    ),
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
              itemCount: recommendations.length,
              scrollCacheExtent: const .pixels(0),
              itemBuilder: (context, index) {
                final place = recommendations[index];
                final selected = _selectedPlaces.containsKey(place.id);

                return LivePlaceData(
                  key: ValueKey(place.id),
                  name: place.name,
                  latitude: place.latitude,
                  longitude: place.longitude,
                  address: place.address,
                  category: place.category,
                  builder: (context, details, photoDetails) => Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Material(
                      color: selected
                          ? const Color(0xFFE0F2F3)
                          : Colors.white.withValues(alpha: 0.93),
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        onTap: () => _togglePlace(place),
                        borderRadius: BorderRadius.circular(18),
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _placeThumbnail(place, photoDetails),
                                  const SizedBox(width: 10),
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
                                        const SizedBox(height: 3),
                                        Text(
                                          place.category,
                                          style: const TextStyle(
                                            color: muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                        LivePlaceRating(details: details),
                                        if (place.address.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            place.address,
                                            maxLines: 1,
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
                                    size: 23,
                                  ),
                                ],
                              ),
                              LivePlaceCredits(
                                details: details,
                                photoDetails: photoDetails,
                              ),
                            ],
                          ),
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
          'Your trip, day by day',
          description: AiItineraryService.isConfigured
              ? 'AI will organize your selected places into daily routes for the entire trip. Choose your planning method once for all destinations. You can edit every stop afterward.'
              : 'Create a manual trip or use the local route planner.',
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Image.asset(
            'assets/images/6.jpg',
            width: double.infinity,
            height: 220,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: 24),
        const SizedBox(height: 8),
        Center(
          child: Text(
            '${_pace.label} · Up to ${_pace.placesPerDay} places per day',
            style: const TextStyle(color: teal, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 12),
        const Center(
          child: Text(
            'Your places, one beautiful journey',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: darkTeal,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (_budgetAmount != null)
          Text(
            'Total budget: $_budgetAmount $_budgetCurrency',
            textAlign: TextAlign.center,
            style: const TextStyle(color: darkTeal),
          ),
        if (AiItineraryService.isConfigured)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Your trip dates, preferences, places and optional budget are sent to AI to build the itinerary.',
              style: TextStyle(color: muted, fontSize: 12, height: 1.4),
            ),
          ),
        SwitchListTile.adaptive(
          value: _includeMorePlaces,
          activeTrackColor: teal,
          title: const Text(
            'Add additional places to fill your days',
            style: TextStyle(color: darkTeal, fontSize: 13),
          ),
          subtitle: const Text(
            'Discover extra stops near your destination',
            style: TextStyle(color: muted, fontSize: 11),
          ),
          onChanged: (value) {
            setState(() => _includeMorePlaces = value);
          },
        ),
        if (_destinations.length > 1) ...[
          const SizedBox(height: 12),
          for (var i = 0; i < _destinations.length; i++)
            ListTile(
              leading: const Icon(Icons.location_on_outlined, color: teal),
              title: Text(_destinations[i].city),
              subtitle: Text(
                '${_cityDays[i]} days · ${_citySelected(i).length} selected places',
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildingPage() {
    if (_creationError != null && !_isSaving) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.info_outline_rounded, color: teal, size: 44),
          const SizedBox(height: 18),
          const Text(
            'Your trip is not finished yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: darkTeal,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _creationError!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, height: 1.4),
          ),
          if (_automaticPlanning && _destinations.length > 1) ...[
            const SizedBox(height: 20),
            for (var i = 0; i < _destinations.length; i++)
              ListTile(
                leading: Icon(
                  _completedCityPlans.containsKey(i)
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined,
                  color: _completedCityPlans.containsKey(i) ? teal : muted,
                ),
                title: Text(_destinations[i].displayName),
                subtitle: Text(
                  _completedCityPlans.containsKey(i)
                      ? 'Prepared'
                      : 'Not yet prepared',
                ),
              ),
            const SizedBox(height: 8),
            Text(
              '${_completedCityPlans.length} of ${_destinations.length} destinations prepared. Retry continues with unfinished cities.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => _createTrip(
              automatic: _automaticPlanning,
              offline: _creationOffline,
              resume: true,
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry planning'),
          ),
          if (_automaticPlanning && !_creationOffline)
            TextButton(
              onPressed: () => _createTrip(automatic: true, offline: true),
              child: const Text('Use local planner instead'),
            ),
          TextButton(
            onPressed: () => setState(() {
              _completedCityPlans.clear();
              _creationError = null;
              _step = 5;
            }),
            child: const Text('Change planning options'),
          ),
        ],
      );
    }
    final steps = [
      (
        _automaticPlanning ? 'Plan your daily routes' : 'Prepare your trip',
        Icons.map_outlined,
      ),
      ('Create your trip', Icons.luggage_outlined),
      (
        _automaticPlanning ? 'Save places and itinerary' : 'Save your places',
        Icons.bookmark_border_rounded,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset(
              'assets/images/6.jpg',
              width: double.infinity,
              height: 220,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 24),
          const SizedBox(height: 18),
          Text(
            _automaticPlanning
                ? 'Your adventure is coming together'
                : 'Get ready to explore',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: darkTeal,
              fontSize: 29,
              height: 1.15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _destinations.isEmpty
                ? 'Waypoint'
                : Trip.automaticTitle(
                    _destinations.first.displayName,
                    city: _destinations.first.city,
                    destinations: _destinations,
                  ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: teal,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$_tripDays days · $_travelers travelers · ${_selectedPlaces.length} selected places',
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 26),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .9),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white),
            ),
            child: Column(
              children: [
                for (var index = 0; index < steps.length; index++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F0F3),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(steps[index].$2, color: teal, size: 21),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            steps[index].$1,
                            style: const TextStyle(
                              color: darkTeal,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (index < _creationPhase)
                          const Icon(
                            Icons.check_circle_rounded,
                            color: teal,
                            size: 23,
                          )
                        else if (index == _creationPhase)
                          const SizedBox(
                            width: 19,
                            height: 19,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: teal,
                            ),
                          )
                        else
                          const Icon(
                            Icons.circle_outlined,
                            color: muted,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: const LinearProgressIndicator(
                    color: teal,
                    backgroundColor: Color(0xFFE0F0F3),
                  ),
                ),
                const SizedBox(height: 12),
                if (_automaticPlanning &&
                    _destinations.length > 1 &&
                    _creationPhase == 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${_completedCityPlans.length} / ${_destinations.length} cities prepared',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: teal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Text(
                  _creationStatus,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ],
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
      case 7:
        return _pacePage();
      case 8:
        return _budgetPage();
      case 9:
        return _cityDaysPage();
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
                onPressed:
                    _isSaving || _allocating || (_step == 4 && _loadingPlaces)
                    ? null
                    : _step == 5
                    ? () => _createTrip(
                        automatic: true,
                        offline: !AiItineraryService.isConfigured,
                      )
                    : _nextStep,
                icon: _step == 5
                    ? const Icon(Icons.auto_awesome_rounded)
                    : const SizedBox.shrink(),
                label: Text(
                  _step == 4
                      ? 'Continue'
                      : _step == 5
                      ? (AiItineraryService.isConfigured
                            ? (_destinations.length > 1
                                  ? 'Build entire itinerary with AI'
                                  : 'Build itinerary with AI')
                            : 'Build itinerary locally')
                      : 'Continue',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(55),
                  shape: const StadiumBorder(),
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
    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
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
      ),
    );
  }
}
