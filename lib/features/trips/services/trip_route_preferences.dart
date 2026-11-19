import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'route_service.dart';

/// Travel modes are private to the signed-in user. Walking is always used for
/// new legs, while explicit choices are restored when a trip is reopened.
class TripRoutePreferences extends ChangeNotifier {
  final _modes = <String, RouteTransportMode>{};
  String? _tripId;
  String? _userId;
  bool _disposed = false;

  String _key(String from, String to) => '$from|$to';

  RouteTransportMode modeFor(String from, String to) =>
      _modes[_key(from, to)] ?? RouteTransportMode.walking;

  /// Bind one trip and restore travel selections saved in the user's profile.
  /// Failure to access preferences never stops the itinerary from loading.
  Future<void> loadForTrip(String tripId) async {
    if (_tripId == tripId) return;
    _tripId = tripId;
    String? uid;
    try {
      uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      _userId = uid;
      final snapshot = await FirebaseFirestore.instance
        .collection('users').doc(uid).get();
      if (_disposed || _tripId != tripId) return;
      final all = snapshot.data()?['tripTravelModes'];
      final stored = all is Map ? all[tripId] : null;
      if (stored is Map) restoreStoredModes(stored);
    } catch (_) {
      // Current session choices still work without connectivity or profile access.
    }
  }

  /// Merge saved values without overwriting choices made while loading.
  @visibleForTesting
  void restoreStoredModes(Map<dynamic, dynamic> stored) {
    var changed = false;
    for (final entry in stored.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || value is! String ||
          !key.contains('|') || _modes.containsKey(key)) {
        continue;
      }
      for (final mode in RouteTransportMode.values) {
        if (mode.name == value && mode != RouteTransportMode.walking) {
          _modes[key] = mode;
          changed = true;
          break;
        }
      }
    }
    if (changed && !_disposed) notifyListeners();
  }

  Future<void> _save(Map<String, RouteTransportMode> changes) async {
    final tripId = _tripId;
    final uid = _userId;
    if (tripId == null || uid == null || changes.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        for (final entry in changes.entries)
          FieldPath(['tripTravelModes', tripId, entry.key]): entry.value.name,
      });
    } catch (_) {
      // An offline/older profile should not block transport selection.
    }
  }

  void setMode(String from, String to, RouteTransportMode mode) {
    if (modeFor(from, to) == mode) return;
    final key = _key(from, to);
    _modes[key] = mode;
    notifyListeners();
    unawaited(_save({key: mode}));
  }

  void setModes(List<String> stopIds, RouteTransportMode mode) {
    final changes = <String, RouteTransportMode>{};
    for (var i = 0; i < stopIds.length - 1; i++) {
      final key = _key(stopIds[i], stopIds[i + 1]);
      if (modeFor(stopIds[i], stopIds[i + 1]) != mode) {
        _modes[key] = mode;
        changes[key] = mode;
      }
    }
    if (changes.isNotEmpty) {
      notifyListeners();
      unawaited(_save(changes));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
