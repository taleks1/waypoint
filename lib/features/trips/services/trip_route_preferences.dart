import 'package:flutter/foundation.dart';

import 'route_service.dart';

/// Session-scoped transport choices shared by the map and itinerary.
class TripRoutePreferences extends ChangeNotifier {
  final _modes = <String, RouteTransportMode>{};

  String _key(String from, String to) => '$from|$to';

  RouteTransportMode modeFor(String from, String to) =>
      _modes[_key(from, to)] ?? RouteTransportMode.walking;

  void setMode(String from, String to, RouteTransportMode mode) {
    if (modeFor(from, to) == mode) return;
    _modes[_key(from, to)] = mode;
    notifyListeners();
  }

  void setModes(List<String> stopIds, RouteTransportMode mode) {
    var changed = false;
    for (var i = 0; i < stopIds.length - 1; i++) {
      if (modeFor(stopIds[i], stopIds[i + 1]) != mode) {
        _modes[_key(stopIds[i], stopIds[i + 1])] = mode;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }
}
