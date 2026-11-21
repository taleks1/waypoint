import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:waypoint/features/trips/services/local_route_optimizer.dart';

void main() {
  const origin = LatLng(0, 0);
  const locations = <String, LatLng>{
    'a': LatLng(1, 0),
    'b': LatLng(0, 1),
    'c': LatLng(2, 0),
    'd': LatLng(1, 1),
  };
  const calculator = Distance();
  double pathMeters(List<String> order) {
    var total = calculator.as(LengthUnit.Meter, origin, locations[order.first]!);
    for (var i = 1; i < order.length; i++) {
      total += calculator.as(
          LengthUnit.Meter, locations[order[i - 1]]!, locations[order[i]]!);
    }
    return total;
  }

  test('2-opt improves a crossing route without losing or adding places', () {
    final initial = ['a', 'b', 'c', 'd'];
    final optimized = LocalRouteOptimizer.optimize<String>(
      initial, start: origin, location: (id) => locations[id]!);
    expect(optimized.toSet(), initial.toSet());
    expect(optimized.length, initial.length);
    expect(pathMeters(optimized), lessThan(pathMeters(initial)));
    expect(initial, ['a', 'b', 'c', 'd']);
  });

  test('handles one or two places without changing order', () {
    for (final value in <List<String>>[
      [], ['a'], ['a', 'b'],
    ]) {
      expect(LocalRouteOptimizer.optimize<String>(
        value, start: origin, location: (id) => locations[id]!), value);
    }
  });

  test('does not worsen an already short route', () {
    final initial = ['b', 'd', 'a', 'c'];
    final updated = LocalRouteOptimizer.optimize<String>(
      initial, start: origin, location: (id) => locations[id]!);
    expect(pathMeters(updated), lessThanOrEqualTo(pathMeters(initial)));
  });
}
