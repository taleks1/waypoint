import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/shared/widgets/waypoint_background.dart';

void main() {
  testWidgets('welcome photo remains behind transparent app routes',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(scaffoldBackgroundColor: Colors.transparent),
        builder: (context, child) => WaypointBackground(
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Second page')),
                ),
              ),
              child: const Text('Open page'),
            ),
          ),
        ),
      ),
    );

    final background = find.byType(WaypointBackground);
    expect(background, findsOneWidget);
    final decoration = tester.widget<DecoratedBox>(
      find.descendant(of: background, matching: find.byType(DecoratedBox)).first,
    ).decoration as BoxDecoration;
    expect(decoration.image?.image, const AssetImage('assets/images/1.jpg'));
    expect(decoration.image?.opacity, 0.28);

    await tester.tap(find.text('Open page'));
    await tester.pumpAndSettle();
    expect(find.text('Second page'), findsOneWidget);
    expect(background, findsOneWidget);
  });
}
