import 'dart:async';

import 'package:flutter/material.dart';

import '../../explore/models/explore_place.dart';
import '../../explore/services/explore_place_service.dart';
import '../models/trip.dart';
import '../../explore/services/native_google_places_service.dart';
import '../../explore/services/google_place_match_service.dart';
import '../../explore/widgets/google_place_details_sheet.dart';
import '../models/trip_city_schedule.dart';
import '../services/destination_search_service.dart';
import '../services/itinerary_service.dart';

/// Direct place picker for the currently selected itinerary day.
class ItineraryScreen extends StatefulWidget {
  const ItineraryScreen({super.key, required this.trip, this.initialDate});
  final Trip trip;
  final DateTime? initialDate;

  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _bg = Color(0xFFF0F7FA);
  final _places = ExplorePlaceService();
  final _google = NativeGooglePlacesService();
  final _match = GooglePlaceMatchService();
  final _googlePhotos = <String, Future<Map<String, dynamic>?>>{};
  final _backupPhotos = <String, Future<String?>>{};
  List<Map<String, dynamic>> _googleResults = [];
  String? _googleSession;
  final _destinations = DestinationSearchService();
  final _itinerary = ItineraryService();
  final _search = TextEditingController();
  late final DateTime _date;
  double? _latitude;
  double? _longitude;
  Timer? _debounce;
  int _request = 0;
  ExplorePlaceCategory? _category;
  AttractionFilter _attraction = AttractionFilter.all;
  List<ExplorePlace> _results = [];
  bool _loading = true;
  bool _adding = false;
  String? _error;

  Destination? get _dayDestination => widget.trip.destinationForDate(_date);

  String get _city => _dayDestination?.city ?? (widget.trip.city?.trim().isNotEmpty == true
      ? widget.trip.city! : widget.trip.destination.split(',').first.trim());

  @override
  void initState() {
    super.initState();
    final day = DateUtils.dateOnly(widget.initialDate ?? widget.trip.startDate);
    final first = DateUtils.dateOnly(widget.trip.startDate);
    final last = DateUtils.dateOnly(widget.trip.endDate);
    _date = day.isBefore(first) || day.isAfter(last) ? first : day;
    _latitude = _dayDestination?.latitude ?? widget.trip.latitude;
    _longitude = _dayDestination?.longitude ?? widget.trip.longitude;
    _load();
  }

  @override
  void dispose() {
    _request++;
    _debounce?.cancel();
    _search.dispose();
    _places.dispose();
    if (_googleSession != null) _google.releaseSearch(_googleSession!);
    _googlePhotos.clear();
    _backupPhotos.clear();
    _destinations.dispose();
    super.dispose();
  }

  Future<void> _resolveDestination() async {
    if (_latitude != null && _longitude != null) return;
    final country = widget.trip.country ??
        (widget.trip.destination.contains(',')
            ? widget.trip.destination.split(',').last.trim() : '');
    final matches = await _destinations.search(_city);
    for (final match in matches) {
      if (match.city.toLowerCase() == _city.toLowerCase() &&
          (country.isEmpty || match.country.toLowerCase() == country.toLowerCase())) {
        _latitude = match.latitude;
        _longitude = match.longitude;
        return;
      }
    }
    throw StateError('Destination coordinates are missing.');
  }

  void _queueSearch(String value) {
    _debounce?.cancel();
    _request++;
    setState(() {
      _loading = true;
      _error = null;
      _results = [];
      _googleResults = [];
      _googlePhotos.clear();
    });
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  String _googleQuery(String query) {
    if (query.isNotEmpty) return query;
    return switch (_category) {
      ExplorePlaceCategory.restaurants => 'restaurants',
      ExplorePlaceCategory.cafes => 'cafes',
      ExplorePlaceCategory.bars => 'bars',
      ExplorePlaceCategory.nightclubs => 'nightclubs',
      _ => switch (_attraction) {
        AttractionFilter.historical => 'historic landmarks',
        AttractionFilter.religiousSites => 'churches mosques and temples',
        AttractionFilter.museums => 'museums and galleries',
        AttractionFilter.nature => 'parks and nature attractions',
        AttractionFilter.photoSpots => 'scenic viewpoints and landmarks',
        AttractionFilter.entertainment => 'entertainment attractions',
        _ => 'top tourist attractions',
      },
    };
  }

  String get _googleType => switch (_category) {
    ExplorePlaceCategory.restaurants => 'restaurant',
    ExplorePlaceCategory.cafes => 'cafe',
    ExplorePlaceCategory.bars => 'bar',
    ExplorePlaceCategory.nightclubs => 'night_club',
    _ => '',
  };

  Future<void> _load() async {
    _debounce?.cancel();
    final request = ++_request;
    final query = _search.text.trim();
    final category = _category;
    final filter = _attraction;
    final previous = _googleSession;
    _googleSession = null;
    _googlePhotos.clear();
    if (previous != null) unawaited(_google.releaseSearch(previous));
    if (query.length == 1) {
      setState(() {
        _loading = false;
        _results = [];
        _googleResults = [];
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _results = [];
      _googleResults = [];
    });
    try {
      await _resolveDestination();
      if (!mounted || request != _request) return;
      if (NativeGooglePlacesService.supported) {
        final session = 'itinerary-${widget.trip.id}-$request-'
          '${DateTime.now().microsecondsSinceEpoch}';
        _googleSession = session;
        try {
          final results = await _google.search(
            query: '${_googleQuery(query)} in $_city',
            latitude: _latitude!,
            longitude: _longitude!,
            countryCode: _dayDestination?.countryCode
              ?? widget.trip.countryCode ?? '',
            session: session,
            categorical: query.isEmpty,
            includedType: query.isEmpty ? _googleType : '',
          );
          if (!mounted || request != _request) return;
          if (results.isNotEmpty) {
            setState(() {
              _googleResults = results;
              _loading = false;
            });
            return;
          }
        } catch (_) {
          // Google quota, network or empty results: Geoapify is the fallback.
        }
      }
      final results = await _places.getPlaces(
        latitude: _latitude!,
        longitude: _longitude!,
        category: category ?? ExplorePlaceCategory.attractions,
        attractionFilter: filter,
        nameQuery: query,
        radius: 12000,
        strictLocation: _dayDestination != null,
        expectedCountryCode: _dayDestination?.countryCode,
        inferCategory: category == null,
        overrideCategories: category == null ? const [
          'tourism.sights', 'tourism.attraction', 'heritage',
          'building.historic', 'entertainment', 'leisure.park',
          'catering', 'accommodation', 'commercial', 'adult.nightclub',
          'beach', 'natural.mountain',
        ] : null,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _results = [];
        _googleResults = [];
        _error = 'Could not load places in $_city. Check your connection.';
      });
    }
  }

  Future<Map<String, dynamic>?> _googlePhoto(Map<String, dynamic> place) {
    final session = _googleSession;
    final id = place['id']?.toString() ?? '';
    if (session == null || id.isEmpty || place['hasPhoto'] != true) {
      return Future.value(null);
    }
    return _googlePhotos.putIfAbsent(id, () => _google.photo(session, id));
  }

  Future<void> _addGooglePlace(Map<String, dynamic> place) async {
    if (_adding || !widget.trip.canEdit) return;
    final googleId = place['id']?.toString() ?? '';
    final lat = (place['latitude'] as num?)?.toDouble();
    final lon = (place['longitude'] as num?)?.toDouble();
    if (googleId.isEmpty || lat == null || lon == null) return;
    setState(() => _adding = true);
    FocusScope.of(context).unfocus();
    try {
      final independent = await _match.findIndependentMatch(
        place, service: _places,
        countryCode: _dayDestination?.countryCode ?? widget.trip.countryCode);
      if (independent != null) {
        await _itinerary.addPlaceToItinerary(
          tripId: widget.trip.id, date: _date, time: '',
          placeId: independent.id, title: independent.name,
          category: independent.category, address: independent.address,
          latitude: independent.latitude, longitude: independent.longitude,
          cityKey: _dayDestination == null
            ? null : TripCitySchedule.key(_dayDestination!),
          googlePlaceId: googleId,
        );
      } else {
        // The Google ID is safe to keep. Live Google details remain live;
        // no Google title, location or photo is copied to Firestore.
        await _itinerary.addGooglePlaceReference(
          tripId: widget.trip.id, date: _date,
          googlePlaceId: googleId,
          selectedLatitude: lat, selectedLongitude: lon,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add this place: $error')));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<String?> _backupPhoto(ExplorePlace place) {
    if (place.imageUrl.startsWith('https://')) {
      return Future.value(place.imageUrl);
    }
    if (place.id.isEmpty) {
      return Future.value(null);
    }
    return _backupPhotos.putIfAbsent(
      place.id, () => _places.getPlaceImage(place.id));
  }

  Widget _backupThumbnail(ExplorePlace place) => ClipRRect(
    borderRadius: BorderRadius.circular(11),
    child: SizedBox(
      width: 70, height: 70,
      child: FutureBuilder<String?>(
        future: _backupPhoto(place),
        builder: (context, snapshot) {
          final photo = snapshot.data ?? '';
          if (photo.startsWith('https://')) {
            return Image.network(photo,
              width: 70, height: 70, fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _backupPlaceholder(place));
          }
          return _backupPlaceholder(place);
        },
      ),
    ),
  );

  Widget _backupPlaceholder(ExplorePlace place) => ColoredBox(
    color: const Color(0xFFE6F2F4),
    child: Center(child: Icon(_icon(place.category),
      color: _teal, size: 26)),
  );

  String get _cityCountryLabel {
    final destination = _dayDestination;
    final city = destination?.city ?? widget.trip.city ?? _city;
    final country = destination?.country ?? widget.trip.country ?? '';
    return [city, country]
      .where((value) => value.trim().isNotEmpty).join(', ');
  }

  Widget _googleResultCard(Map<String, dynamic> place) {
    final name = place['name']?.toString() ?? 'Place';
    final address = place['address']?.toString() ?? '';
    void details() {
      final lat = (place['latitude'] as num).toDouble();
      final lon = (place['longitude'] as num).toDouble();
      showGooglePlaceDetails(context, name: name,
        latitude: lat, longitude: lon, address: address,
        googleId: place['id']?.toString(),
        loadedDetails: _googlePhoto(place).then(
          (photo) => <String, dynamic>{...place, ...?photo}),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFDCE8ED))),
          child: Row(children: [
            InkWell(
              onTap: details,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(width: 68, height: 68,
                  child: FutureBuilder<Map<String, dynamic>?>(
                    future: _googlePhoto(place),
                    builder: (context, snapshot) {
                      final url = snapshot.data?['photoUrl']?.toString() ?? '';
                      return url.startsWith('https://')
                        ? Image.network(url, fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                              const Icon(Icons.place_outlined, color: _teal))
                        : const ColoredBox(
                            color: Color(0xFFE6F2F4),
                            child: Center(child: Icon(
                              Icons.place_outlined, color: _teal)));
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(child: InkWell(
              onTap: details,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _dark, fontSize: 13,
                      fontWeight: FontWeight.w800)),
                  if (_cityCountryLabel.isNotEmpty || address.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.location_on_outlined,
                        color: _muted, size: 13),
                      const SizedBox(width: 3),
                      Expanded(child: Text(
                        _cityCountryLabel.isNotEmpty
                          ? _cityCountryLabel : address,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _muted, fontSize: 11))),
                    ]),
                  ],
                  const SizedBox(height: 4),
                  const Text('Google Maps', style: TextStyle(
                    fontSize: 12, color: Color(0xFF5E5E5E))),
                ],
              ),
            )),
            IconButton(
              tooltip: 'Add $name',
              onPressed: _adding ? null : () => _addGooglePlace(place),
              icon: const Icon(Icons.add_circle_outline,
                color: _teal, size: 23)),
          ]),
        ),
      ),
    );
  }

  Future<void> _addPlace(ExplorePlace place) async {
    if (_adding || !widget.trip.canEdit) return;
    setState(() => _adding = true);
    FocusScope.of(context).unfocus();
    try {
      await _itinerary.addPlaceToItinerary(
        tripId: widget.trip.id, date: _date, time: '',
        placeId: place.id, title: place.name, category: place.category,
        address: place.address, latitude: place.latitude,
        longitude: place.longitude, imageUrl: place.imageUrl,
        cityKey: _dayDestination == null ? null : TripCitySchedule.key(_dayDestination!),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add this place. Try again.')));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _addCustom() async {
    if (_adding || !widget.trip.canEdit) return;
    var title = '';
    var note = '';
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add custom activity'),
        content: SingleChildScrollView(child: Form(key: form, child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Activity name *'),
              onChanged: (value) => title = value,
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter an activity name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
              onChanged: (value) => note = value,
              maxLines: 3,
            ),
          ],
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(dialogContext, true);
          }, child: const Text('Add')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _adding = true);
    try {
      await _itinerary.addActivity(tripId: widget.trip.id, date: _date,
        title: title, time: '', description: note);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not add activity.')),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  IconData _icon(String category) {
    final value = category.toLowerCase();
    if (value.contains('cafe')) return Icons.local_cafe_outlined;
    if (value.contains('restaurant') || value.contains('food')) return Icons.restaurant_outlined;
    if (value.contains('bar') || value.contains('nightclub')) return Icons.local_bar_outlined;
    if (value.contains('museum') || value.contains('historical')) return Icons.museum_outlined;
    if (value.contains('nature')) return Icons.park_outlined;
    if (value.contains('shopping')) return Icons.shopping_bag_outlined;
    if (value.contains('accommodation')) return Icons.hotel_outlined;
    return Icons.place_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final day = MaterialLocalizations.of(context).formatFullDate(_date);
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: _dark,
        title: const Text('Add a place', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Explore $_city', style: const TextStyle(
                    color: _dark, fontSize: 23, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(day, style: const TextStyle(color: _muted, fontSize: 13)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: _queueSearch,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      labelText: 'Search places in $_city',
                      prefixIcon: const Icon(Icons.search_rounded, color: _teal),
                      suffixIcon: IconButton(
                        tooltip: 'Clear search',
                        onPressed: () { _search.clear(); _load(); },
                        icon: const Icon(Icons.close_rounded, color: _muted),
                      ),
                      filled: true, fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(15),
                        borderSide: BorderSide.none),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  for (final category in <ExplorePlaceCategory?>[null, ...ExplorePlaceCategory.values])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category?.label ?? 'All'),
                        selected: _category == category,
                        onSelected: (_) {
                          setState(() { _category = category; _attraction = AttractionFilter.all; });
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_category == ExplorePlaceCategory.attractions)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  children: [
                    for (final filter in AttractionFilter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(filter.label),
                          selected: _attraction == filter,
                          onSelected: (_) {
                            setState(() => _attraction = filter);
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Row(children: [
                Expanded(child: Text(_search.text.trim().isEmpty ? 'Suggested places' : 'Search results',
                  style: const TextStyle(color: _dark, fontWeight: FontWeight.w800))),
                Text(_googleResults.isNotEmpty ? 'Google Maps' : 'Geoapify (backup)',
                  style: const TextStyle(color: _muted, fontSize: 12)),
                const SizedBox(width: 8),
                if (_adding) const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: OutlinedButton.icon(
                onPressed: _adding ? null : _addCustom,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add custom activity'),
              ),
            ),
              ],
            )),
            if (_loading || _error != null ||
                (_googleResults.isEmpty && _results.isEmpty))
              SliverFillRemaining(
                hasScrollBody: false,
                child: _loading
                  ? const Center(child: CircularProgressIndicator(color: _teal))
                  : _error != null
                      ? Center(child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            OutlinedButton(onPressed: _load, child: const Text('Try again')),
                          ]),
                        ))
                      : Center(child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(_search.text.trim().length == 1
                              ? 'Enter at least 2 characters to search.'
                              : 'No matching places. Try another name or category.',
                            textAlign: TextAlign.center))),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                                if (_googleResults.isNotEmpty) {
                                  return _googleResultCard(_googleResults[index]);
                                }
                                final place = _results[index];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Material(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: _adding ? null : () => _addPlace(place),
                                      child: Container(
                                        padding: const EdgeInsets.all(9),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(
                                            color: const Color(0xFFDCE8ED))),
                                        child: Row(children: [
                                          _backupThumbnail(place),
                                          const SizedBox(width: 11),
                                          Expanded(child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(place.name, maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: _dark, fontSize: 13,
                                                  fontWeight: FontWeight.w800)),
                                              const SizedBox(height: 5),
                                              Text(place.category, maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: _teal, fontSize: 11,
                                                  fontWeight: FontWeight.w600)),
                                              if (_cityCountryLabel.isNotEmpty ||
                                                  place.address.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  _cityCountryLabel.isNotEmpty
                                                    ? _cityCountryLabel
                                                    : place.address,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: _muted, fontSize: 11)),
                                              ],
                                            ],
                                          )),
                                          IconButton(
                                            tooltip: 'Add ${place.name}',
                                            onPressed: _adding ? null
                                              : () => _addPlace(place),
                                            icon: const Icon(
                                              Icons.add_circle_outline_rounded,
                                              color: _teal, size: 24)),
                                        ]),
                                      ),
                                    ),
                                  ),
                                );
                              },
                              childCount: _googleResults.isNotEmpty
                                ? _googleResults.length : _results.length,
                            ),
                          ),
                        ),
          ],
        ),
      ),
    );
  }
}
