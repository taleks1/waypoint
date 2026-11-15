import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Live, user-requested Google enrichment. Never persisted to Firestore.
class NativeGooglePlacesService {
  static const _channel = MethodChannel('waypoint/google_places');
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<List<Map<String, dynamic>>> search({
    required String query, required double latitude, required double longitude,
    required String session, String countryCode = '',
  }) async {
    if (!supported) return [];
    final rows = await _channel.invokeListMethod<dynamic>('search', {
      'query': query, 'latitude': latitude, 'longitude': longitude, 'session': session,
      'countryCode': countryCode,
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
    String address = '',
  }) async {
    if (!supported) return null;
    final result = await _channel.invokeMapMethod<String, dynamic>('details', {
      'name': name, 'latitude': latitude, 'longitude': longitude, 'address': address,
    }).timeout(const Duration(seconds: 35));
    return result;
  }
}
