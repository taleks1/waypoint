import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/services/route_service.dart';
import 'package:waypoint/features/trips/services/trip_route_preferences.dart';
import 'package:waypoint/features/trips/widgets/trip_timeline_widgets.dart';

void main() {
  test('transport choices are shared per ordered leg, not across unrelated legs', () {
    final preferences = TripRoutePreferences();
    addTearDown(preferences.dispose);
    var changes = 0;
    preferences.addListener(() => changes++);
    expect(preferences.modeFor('a', 'b'), RouteTransportMode.walking);
    preferences.setMode('a', 'b', RouteTransportMode.driving);
    expect(preferences.modeFor('a', 'b'), RouteTransportMode.driving);
    expect(preferences.modeFor('b', 'a'), RouteTransportMode.walking);
    expect(preferences.modeFor('b', 'c'), RouteTransportMode.walking);
    preferences.setMode('a', 'b', RouteTransportMode.driving);
    expect(changes, 1);
    preferences.setModes(['a', 'b', 'c'], RouteTransportMode.cycling);
    expect(preferences.modeFor('a', 'b'), RouteTransportMode.cycling);
    expect(preferences.modeFor('b', 'c'), RouteTransportMode.cycling);
    expect(changes, 2);
  });

  test('stored transport modes restore and keep new in-session choices', () {
    final preferences = TripRoutePreferences();
    addTearDown(preferences.dispose);
    var changes = 0;
    preferences.addListener(() => changes++);
    preferences.setMode('a', 'b', RouteTransportMode.transit);
    preferences.restoreStoredModes({
      'a|b': 'driving',
      'b|c': 'cycling',
      'c|d': 'walking',
      'bad-key': 'unknown',
      'broken': 'driving',
    });
    expect(preferences.modeFor('a', 'b'), RouteTransportMode.transit);
    expect(preferences.modeFor('b', 'c'), RouteTransportMode.cycling);
    expect(preferences.modeFor('c', 'd'), RouteTransportMode.walking);
    expect(preferences.modeFor('broken', 'key'), RouteTransportMode.walking);
    expect(changes, 2);
  });

  testWidgets('shared travel row opens mode picker and updates transport icon',
      (tester) async {
    var mode = RouteTransportMode.walking;
    var directionsOpened = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: StatefulBuilder(
        builder: (context, setState) => TripTimelineTravelRow(
          mode: mode,
          label: '10 min · 750 m',
          onSelect: () async {
            final next = await showTripTransportPicker(context,
              from: 'First place', to: 'Second place', current: mode);
            if (next != null) setState(() => mode = next);
          },
          onDirections: () => directionsOpened = true,
        ),
      )),
    ));
    expect(find.byIcon(Icons.directions_walk_rounded), findsOneWidget);
    expect(find.text('Walking'), findsOneWidget);
    await tester.tap(find.text('10 min · 750 m'));
    await tester.pumpAndSettle();
    expect(find.text('How will you travel?'), findsOneWidget);
    await tester.tap(find.text('Driving'));
    await tester.pumpAndSettle();
    expect(mode, RouteTransportMode.driving);
    expect(find.byIcon(Icons.directions_car_rounded), findsOneWidget);
    expect(find.text('Driving'), findsOneWidget);
    await tester.tap(find.text('Directions'));
    expect(directionsOpened, isTrue);
  });

  testWidgets('transport picker scrolls on a short screen', (tester) async {
    tester.view.physicalSize = const Size(320, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    RouteTransportMode? selected;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                selected = await showTripTransportPicker(
                  context,
                  from: 'First place',
                  to: 'Second place',
                  current: RouteTransportMode.walking,
                );
              },
              child: const Text('Choose transport'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Choose transport'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Public Transit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Public Transit'));
    await tester.pumpAndSettle();
    expect(selected, RouteTransportMode.transit);
    expect(tester.takeException(), isNull);
  });

}
