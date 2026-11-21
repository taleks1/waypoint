import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_route_marker.dart';

void main() {
  test('every stop is numbered, without START or FINISH text', () {
    for (var i = 0; i < 6; i++) {
      final label = TripRouteMarkerLabels.forStop(
        index: i, count: 6, selectedDay: true, startsAtGps: false);
      expect(label.text, '${i + 1}');
    }
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 6, selectedDay: true, startsAtGps: false).role,
      TripRouteStopRole.start);
    expect(TripRouteMarkerLabels.forStop(
      index: 5, count: 6, selectedDay: true, startsAtGps: false).role,
      TripRouteStopRole.finish);
  });

  test('GPS origin is separate; place numbering still starts at one', () {
    expect(TripRouteMarkerLabels.gps.text, 'GPS');
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 3, selectedDay: true, startsAtGps: true).text,
      '1');
    expect(TripRouteMarkerLabels.forStop(
      index: 2, count: 3, selectedDay: true, startsAtGps: true).text,
      '3');
  });

  test('single stop and all-days view use the same compact numbers', () {
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 1, selectedDay: true, startsAtGps: false).text,
      '1');
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 1, selectedDay: true, startsAtGps: true).text,
      '1');
    for (var i = 0; i < 5; i++) {
      expect(TripRouteMarkerLabels.forStop(
        index: i, count: 5, selectedDay: false, startsAtGps: false).text,
        '${i + 1}');
    }
  });

  test('pin dimensions remain compact for single and double digits', () {
    expect(TripRouteMarkerLabels.width('1'), 36);
    expect(TripRouteMarkerLabels.width('12'), 38);
    expect(TripRouteMarkerGraphic.height, 42);
  });

  testWidgets('numbered and GPS map pins paint without exception',
      (tester) async {
    for (final label in ['1', '12', 'GPS']) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: Center(child: TripRouteMarkerGraphic(
          label: label, color: Colors.teal)),
      )));
      expect(find.byType(TripRouteMarkerGraphic), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
