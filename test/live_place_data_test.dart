import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/explore/widgets/live_place_preview.dart';

void main() {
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
