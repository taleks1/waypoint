import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/splash/screens/welcome_screen.dart';
import 'package:waypoint/features/splash/screens/onboarding_screen.dart';
import 'package:waypoint/main.dart';
import 'package:waypoint/shared/widgets/waypoint_form_style.dart';

void main() {
  test('shared form style has fixed labels and underlined error states', () {
    const theme = WaypointFormStyle.theme;
    expect(theme.filled, isFalse);
    expect(theme.floatingLabelBehavior, FloatingLabelBehavior.always);
    expect(theme.enabledBorder, isA<UnderlineInputBorder>());
    expect(theme.errorBorder, isA<UnderlineInputBorder>());
    expect((theme.errorBorder! as UnderlineInputBorder).borderSide.color,
        WaypointFormStyle.danger);
    final field = WaypointFormStyle.field('Email');
    expect(field.enabledBorder, theme.enabledBorder);
    expect(field.errorBorder, theme.errorBorder);
    expect(field.contentPadding, theme.contentPadding);
    expect(field.contentPadding, const EdgeInsets.fromLTRB(0, 14, 0, 5));
  });

  testWidgets('Waypoint opens with its welcome screen', (tester) async {
    await tester.pumpWidget(const WaypointApp());

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('waypoint'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('I already have an account'), findsOneWidget);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, 'Waypoint');
    expect(app.theme!.textTheme.bodyMedium!.fontFamily, 'Plus Jakarta Sans');
    expect(app.theme!.textTheme.titleLarge!.fontFamily, 'Plus Jakarta Sans');
    expect(app.theme!.dialogTheme.titleTextStyle!.fontFamily,
        'Plus Jakarta Sans');
    expect(app.theme!.navigationBarTheme.labelTextStyle!.resolve({})!.fontFamily,
        'Plus Jakarta Sans');
    expect(tester.takeException(), isNull);
  });

  testWidgets('onboarding ends with Get started and no Skip', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Get started'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
