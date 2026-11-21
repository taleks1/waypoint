import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'google_place_popularity_ranker.dart';

/// Live, user-requested Google enrichment. Never persisted to Firestore.
class NativeGooglePlacesService {
  static const _channel = MethodChannel('waypoint/google_places');
  // Coalesce only concurrent requests. Completed Google content is not cached,
  // indexed or stored, in accordance with Google Places restrictions.
  static final _pendingDetails =
      <String, Future<Map<String, dynamic>?>>{};
  static final _pendingPhotos =
      <String, Future<Map<String, dynamic>?>>{};

  static final _pendingDestinationPhotos = <String, Future<Map<String, dynamic>?>>{};

  Future<Map<String, dynamic>?> destinationPhoto({
    required String city, required String country, required String countryCode,
    required double latitude, required double longitude,
  }) {
    if (!supported || city.trim().isEmpty || country.trim().isEmpty ||
        !latitude.isFinite || !longitude.isFinite) {
      return Future.value(null);
    }
    final key = '${city.trim().toLowerCase()}|${country.trim().toLowerCase()}|$latitude|$longitude';
    final pending = _pendingDestinationPhotos[key];
    if (pending != null) return pending;
    late final Future<Map<String, dynamic>?> request;
    request = (() async {
      try {
        return await _channel.invokeMapMethod<String, dynamic>('destinationPhoto', {
          'city': city, 'country': country, 'countryCode': countryCode,
          'latitude': latitude, 'longitude': longitude,
        }).timeout(const Duration(seconds: 40));
      } catch (error) {
        debugPrint('Google destination photo unavailable: ${error.runtimeType}');
        return null;
      } finally {
        if (identical(_pendingDestinationPhotos[key], request)) {
          _pendingDestinationPhotos.remove(key);
        }
      }
    })();
    _pendingDestinationPhotos[key] = request;
    return request;
  }

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<List<Map<String, dynamic>>> search({
    required String query, required double latitude, required double longitude,
    required String session, String countryCode = '',
    String includedType = '', bool categorical = false,
  }) async {
    if (!supported) return [];
    final rows = await _channel.invokeListMethod<dynamic>('search', {
      'query': query, 'latitude': latitude, 'longitude': longitude, 'session': session,
      'countryCode': countryCode, 'includedType': includedType, 'categorical': categorical,
    }).timeout(const Duration(seconds: 30));
    final places = (rows ?? []).whereType<Map>().map((row) =>
        Map<String, dynamic>.from(row)).toList();
    // Browse categories favor widely reviewed, well-rated places. Explicit
    // name searches retain the provider's relevance order.
    // Rank all 20 existing search responses before showing up to 15.
    // This is the same single Google search request and the same UI size.
    return (categorical ? GooglePlacePopularityRanker.rank(places) : places)
        .take(15).toList();
  }

  Future<Map<String, dynamic>?> photo(String session, String id) async {
    try {
      return await _channel.invokeMapMethod<String, dynamic>('photo', {
        'session': session, 'id': id,
      }).timeout(const Duration(seconds: 20));
    } catch (_) {
      return null;
    }
  }

  Future<void> releaseSearch(String session) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('releaseSearch', {'session': session});
    } catch (_) {
      // The activity may already have been destroyed.
    }
  }

  Future<Map<String, dynamic>?> details({
    required String name, required double latitude, required double longitude,
    String address = '', bool deferPhoto = false,
  }) async {
    if (!supported) return null;
    final result = await _channel.invokeMapMethod<String, dynamic>('details', {
      'name': name, 'latitude': latitude, 'longitude': longitude, 'address': address,
      'deferPhoto': deferPhoto,
    }).timeout(const Duration(seconds: 35));
    return result;
  }

  /// Fetch fresh Google content using only the exempt, persisted Place ID.
  /// Titles, photos, addresses and coordinates must not be stored long-term.
  Future<Map<String, dynamic>?> detailsById(String id, {
    bool deferPhoto = true,
  }) {
    if (!supported || id.trim().isEmpty) return Future.value(null);
    final key = '${id.trim()}|$deferPhoto';
    final pending = _pendingDetails[key];
    if (pending != null) return pending;

    late final Future<Map<String, dynamic>?> request;
    request = (() async {
      try {
        return await _channel.invokeMapMethod<String, dynamic>(
          'detailsById', {'id': id.trim(), 'deferPhoto': deferPhoto},
        ).timeout(const Duration(seconds: 30));
      } finally {
        if (identical(_pendingDetails[key], request)) {
          _pendingDetails.remove(key);
        }
      }
    })();
    _pendingDetails[key] = request;
    return request;
  }

  Future<Map<String, dynamic>?> detailPhoto(String token) {
    if (!supported || token.isEmpty) return Future.value(null);
    final pending = _pendingPhotos[token];
    if (pending != null) return pending;
    late final Future<Map<String, dynamic>?> request;
    request = (() async {
      try {
        return await _channel.invokeMapMethod<String, dynamic>(
          'detailPhoto', {'token': token},
        ).timeout(const Duration(seconds: 20));
      } catch (error) {
        debugPrint('Google detail photo unavailable: ${error.runtimeType}');
        return null;
      } finally {
        if (identical(_pendingPhotos[token], request)) {
          _pendingPhotos.remove(token);
        }
      }
    })();
    _pendingPhotos[token] = request;
    return request;
  }

}
