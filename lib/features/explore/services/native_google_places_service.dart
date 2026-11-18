import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Live, user-requested Google enrichment. Never persisted to Firestore.
class NativeGooglePlacesService {
  static const _channel = MethodChannel('waypoint/google_places');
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
    return (rows ?? []).whereType<Map>().map((row) =>
        Map<String, dynamic>.from(row)).toList();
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
  }) async {
    if (!supported || id.trim().isEmpty) return null;
    final data = await _channel.invokeMapMethod<String, dynamic>(
      'detailsById', {'id': id.trim(), 'deferPhoto': deferPhoto},
    ).timeout(const Duration(seconds: 30));
    return data;
  }

  Future<Map<String, dynamic>?> detailPhoto(String token) async {
    if (!supported || token.isEmpty) return null;
    try {
      return await _channel.invokeMapMethod<String, dynamic>('detailPhoto', {'token': token})
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      debugPrint('Google detail photo unavailable: ${error.runtimeType}');
      return null;
    }
  }
}
