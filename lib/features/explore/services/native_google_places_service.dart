import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Live, user-requested Google enrichment. Never persisted to Firestore.
class NativeGooglePlacesService {
  static const _channel = MethodChannel('waypoint/google_places');
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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
