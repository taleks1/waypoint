import 'package:latlong2/latlong.dart';

/// Improve an already-selected day's stop order using only geographic
/// coordinates. No network calls, map services, or API keys are involved.
///
/// A bounded 2-opt pass removes avoidable crossings. Each change strictly
/// decreases the approximate straight-line route; actual road travel may
/// differ. Call only for flexible, untimed stops (never bookings).
class LocalRouteOptimizer {
  const LocalRouteOptimizer._();

  static List<T> optimize<T>(
    List<T> places, {
    required LatLng Function(T) location,
    LatLng? start,
    LatLng? end,
    int maxPasses = 8,
  }) {
    if (places.length < 3 || maxPasses <= 0) {
      return List<T>.of(places);
    }
    const calculator = Distance();
    final order = List<T>.of(places);
    double meters(LatLng a, LatLng b) =>
        calculator.as(LengthUnit.Meter, a, b);
    double totalLength(List<T> values) {
      var length = start == null ? 0.0
          : meters(start, location(values.first));
      for (var i = 1; i < values.length; i++) {
        length += meters(location(values[i - 1]), location(values[i]));
      }
      if (end != null) length += meters(location(values.last), end);
      return length;
    }

    var best = totalLength(order);
    // Stop quickly when nothing improves. For the usual 3-9 daily stops,
    // this is a tiny amount of local work compared with any API request.
    for (var pass = 0; pass < maxPasses; pass++) {
      var improved = false;
      for (var first = 0; first < order.length - 1; first++) {
        for (var last = first + 1; last < order.length; last++) {
          final candidate = <T>[
            ...order.take(first),
            ...order.sublist(first, last + 1).reversed,
            ...order.skip(last + 1),
          ];
          final distance = totalLength(candidate);
          if (distance + 0.01 < best) {
            order..clear()..addAll(candidate);
            best = distance;
            improved = true;
          }
        }
      }
      if (!improved) break;
    }
    return order;
  }
}
