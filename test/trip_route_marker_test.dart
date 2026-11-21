import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_route_marker.dart';

void main() {
  test('single-day route marks the first and last stops', () {
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 3, selectedDay: true, startsAtGps: false).text,
      'START 1');
    expect(TripRouteMarkerLabels.forStop(
      index: 1, count: 3, selectedDay: true, startsAtGps: false).text,
      '2');
    expect(TripRouteMarkerLabels.forStop(
      index: 2, count: 3, selectedDay: true, startsAtGps: false).text,
      '3 FINISH');
  });

  test('with GPS, GPS is start and last stop is finish', () {
    expect(TripRouteMarkerLabels.gps.text, 'START');
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 3, selectedDay: true, startsAtGps: true).text,
      '1');
    expect(TripRouteMarkerLabels.forStop(
      index: 2, count: 3, selectedDay: true, startsAtGps: true).text,
      '3 FINISH');
  });

  test('single-stop route and all-days view do not invent endpoints', () {
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 1, selectedDay: true, startsAtGps: false).text,
      'START · FINISH');
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 1, selectedDay: true, startsAtGps: true).text,
      '1 FINISH');
    expect(TripRouteMarkerLabels.forStop(
      index: 0, count: 3, selectedDay: false, startsAtGps: false).text,
      '1');
    expect(TripRouteMarkerLabels.forStop(
      index: 2, count: 3, selectedDay: false, startsAtGps: false).text,
      '3');
  });

  testWidgets('route pin has a visible text label', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: Center(child: TripRouteMarkerGraphic(
        label: 'START 1', color: Colors.green)),
    )));
    expect(find.byType(TripRouteMarkerGraphic), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
