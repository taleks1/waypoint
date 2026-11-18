import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/live_place_preview.dart';

void main() {
  testWidgets('saved Google ID fetches exact place even without coordinates',
      (tester) async {
    const channel = MethodChannel('waypoint/google_places');
    final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final previousPlatform = debugDefaultTargetPlatformOverride;
    var idRequests = 0;
    var nameSearches = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      messenger.setMockMethodCallHandler(channel, (call) {
        if (call.method == 'detailsById') {
          idRequests++;
          expect(call.arguments['id'], 'ChIJexact');
          expect(call.arguments['deferPhoto'], true);
          return SynchronousFuture<Object?>({
            'id': 'ChIJexact', 'name': 'Exact Google place',
          });
        }
        if (call.method == 'details') nameSearches++;
        return SynchronousFuture<Object?>(null);
      });
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: LivePlaceData(
          name: 'Saved place', latitude: null, longitude: null,
          address: '', googlePlaceId: 'ChIJexact',
          builder: (context, details, photo) =>
            FutureBuilder<Map<String, dynamic>?>(
              future: details,
              builder: (context, snapshot) =>
                Text(snapshot.data?['name']?.toString() ?? 'Loading'),
            ),
        ),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Exact Google place'), findsOneWidget);
      expect(idRequests, 1);
      expect(nameSearches, 0);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('parallel cards reuse one in-flight Google Place ID request',
      (tester) async {
    const channel = MethodChannel('waypoint/google_places');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final oldPlatform = debugDefaultTargetPlatformOverride;
    final pending = Completer<Map<String, dynamic>>();
    var requests = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      messenger.setMockMethodCallHandler(channel, (call) {
        if (call.method == 'detailsById') {
          requests++;
          return pending.future;
        }
        return SynchronousFuture<Object?>(null);
      });
      Widget card(String key) => LivePlaceData(
        key: ValueKey(key), name: 'Google place',
        latitude: null, longitude: null, address: '',
        googlePlaceId: 'ChIJparallel',
        builder: (context, details, _) =>
            FutureBuilder<Map<String, dynamic>?>(
              future: details,
              builder: (context, snapshot) =>
                  Text(snapshot.data?['name']?.toString() ?? 'Loading'),
            ),
      );
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: Column(children: [card('one'), card('two')]),
      )));
      await tester.pump();
      expect(requests, 1);
      pending.complete({'name': 'Google location'});
      await tester.pumpAndSettle();
      expect(find.text('Google location'), findsNWidgets(2));
    } finally {
      if (!pending.isCompleted) pending.complete({});
      await tester.pumpWidget(const SizedBox.shrink());
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = oldPlatform;
    }
  });

  testWidgets('opening hours are available before a pending photo request', (tester) async {
    const channel = MethodChannel('waypoint/google_places');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final pendingPhoto = Completer<Map<String, dynamic>>();
    final originalPlatform = debugDefaultTargetPlatformOverride;
    var detailCalls = 0;
    var photoCalls = 0;

    // Widget tests check that global debug settings are restored before the
    // test callback returns (addTearDown alone is too late for that check).
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      messenger.setMockMethodCallHandler(channel, (call) {
        if (call.method == 'details') {
          detailCalls++;
          expect(call.arguments['deferPhoto'], true);
          return SynchronousFuture<Object?>(<String, dynamic>{
            'hours': ['Monday: 9:00 AM – 5:00 PM'],
            'photoToken': 'test-token',
          });
        }
        if (call.method == 'detailPhoto') {
          photoCalls++;
          expect(call.arguments['token'], 'test-token');
          return pendingPhoto.future;
        }
        return SynchronousFuture<Object?>(null);
      });

      await tester.pumpWidget(MaterialApp(home: Scaffold(body: LivePlaceData(
        name: 'Museum', latitude: 41.9, longitude: 12.5, address: '',
        builder: (context, details, photoDetails) => Column(children: [
          FutureBuilder<Map<String, dynamic>?>(future: details, builder: (context, snapshot) =>
            Text(snapshot.data == null ? 'No hours' : 'Hours ready')),
          FutureBuilder<Map<String, dynamic>?>(future: photoDetails, builder: (context, snapshot) =>
            Text(snapshot.data == null ? 'Photo pending' : 'Photo ready')),
        ]),
      ))));
      await tester.pumpAndSettle();
      expect(find.text('Hours ready'), findsOneWidget);
      expect(find.text('Photo pending'), findsOneWidget);
      expect(detailCalls, 1);
      expect(photoCalls, 1);

      pendingPhoto.complete({'photoUrl': 'https://example.com/photo.jpg'});
      await tester.pumpAndSettle();
      expect(find.text('Photo ready'), findsOneWidget);
      expect(find.text('Hours ready'), findsOneWidget);
      expect(detailCalls, 1);
      expect(photoCalls, 1);
    } finally {
      if (!pendingPhoto.isCompleted) {
        pendingPhoto.complete(<String, dynamic>{});
      }
      try {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = originalPlatform;
      }
    }
  });
}
