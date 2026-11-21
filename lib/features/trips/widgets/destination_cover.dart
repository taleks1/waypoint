import 'package:flutter/material.dart';

import '../../explore/services/native_google_places_service.dart';
import '../../explore/services/wikimedia_photo_service.dart';
import '../../explore/widgets/live_place_preview.dart';
import '../models/trip.dart';
import 'static_trip_city_covers.dart';
import '../services/destination_search_service.dart';

/// Multi-city trips use their first actual destination as the cover.
Destination? tripCoverDestination(Trip trip) {
  if (trip.destinations.isNotEmpty) return trip.destinations.first;
  final lat = trip.latitude;
  final lng = trip.longitude;
  final parts = trip.destination.split(',');
  final city = trip.city?.trim().isNotEmpty == true
      ? trip.city!.trim() : parts.first.trim();
  final country = trip.country?.trim().isNotEmpty == true
      ? trip.country!.trim() : (parts.length > 1 ? parts.last.trim() : '');
  final validCoordinates = lat != null && lng != null &&
      lat.isFinite && lng.isFinite;
  final hasBundledCover = staticTripCityCover(city, country,
    countryCode: trip.countryCode ?? '') != null;
  if (city.isEmpty || (!hasBundledCover &&
      (!validCoordinates || country.isEmpty))) {
    return null;
  }
  // Legacy trips may lack coordinates. A bundled cover does not need them;
  // never request an online image for a known static city.
  return Destination(city: city, country: country,
    countryCode: trip.countryCode ?? '',
    latitude: validCoordinates ? lat! : 0.0,
    longitude: validCoordinates ? lng! : 0.0);
}

/// A destination-specific image; never substitute a photograph of another city.
class DestinationCover extends StatefulWidget {
  const DestinationCover({
    super.key, required this.destination, this.foreground,
    this.photoLoader,
  });

  final Destination? destination;
  final Widget? foreground;
  /// Optional photo loader for deterministic tests; bundled covers never call it.
  final Future<Map<String, dynamic>?> Function(Destination)? photoLoader;

  @override
  State<DestinationCover> createState() => _DestinationCoverState();
}

class _DestinationCoverState extends State<DestinationCover> {
  Future<Map<String, dynamic>?>? _photo;

  String _key(Destination? d) => d == null ? '' :
      '${d.city}|${d.country}|${d.countryCode}|${d.latitude}|${d.longitude}';

  void _load() {
    final d = widget.destination;
    _photo = d == null || staticTripCityCover(d.city, d.country,
        countryCode: d.countryCode) != null
        ? null : (widget.photoLoader?.call(d) ?? _loadCover(d));
  }

  Future<Map<String, dynamic>?> _loadCover(Destination d) async {
    final wiki = await WikimediaPhotoService.photo(name: d.city,
      latitude: d.latitude, longitude: d.longitude, country: d.country,
      city: true, preferAttributionFree: true);
    if (wiki != null) return wiki;
    return NativeGooglePlacesService().destinationPhoto(
      city: d.city, country: d.country, countryCode: d.countryCode,
      latitude: d.latitude, longitude: d.longitude,
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DestinationCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_key(oldWidget.destination) != _key(widget.destination) ||
        oldWidget.photoLoader != widget.photoLoader) {
      _load();
    }
  }

  Widget _placeholder() => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xFFE4ECEE), Color(0xFFB6CDD2)],
      ),
    ),
    child: Center(child: Icon(Icons.location_on_outlined,
      color: Color(0xFF527487), size: 38)),
  );

  @override
  Widget build(BuildContext context) {
    final d = widget.destination;
    final fixed = d == null ? null : staticTripCityCover(d.city, d.country,
        countryCode: d.countryCode);
    if (fixed != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            fixed.assetPath,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _placeholder(),
          ),
          if (widget.foreground != null) widget.foreground!,
        ],
      );
    }

    // Other cities use the existing live Wikimedia / Google provider logic.
    return FutureBuilder<Map<String, dynamic>?>(
      future: _photo,
      builder: (context, snapshot) {
        final data = snapshot.connectionState == ConnectionState.done
          ? snapshot.data : null;
        final url = data?['photoUrl']?.toString() ?? '';
        final hasPhoto = url.startsWith('https://');
        return Stack(
          fit: StackFit.expand,
          children: [
            if (hasPhoto)
              Image.network(url,
                headers: WikimediaPhotoService.imageHeaders(url),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _placeholder())
            else
              _placeholder(),
            if (widget.foreground != null) widget.foreground!,
            // Keep legally required provider credits with the live photograph,
            // but never reserve a separate row underneath the trip cover.
            if (data != null && hasPhoto &&
                data['attributionRequired'] != false)
              Align(
                alignment: Alignment.bottomRight,
                child: GoogleCreditStrip(data: data,
                  includeGoogle: data['photoSource'] != 'wikimedia',
                  overlay: true),
              ),
          ],
        );
      },
    );
  }
}
