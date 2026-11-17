import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_ui_style.dart';

void main() {
  test('trip forms keep floating labels and outlined error states', () {
    final field = TripUiStyle.field('Trip name *');
    expect(field.labelText, 'Trip name *');
    expect(field.floatingLabelBehavior, FloatingLabelBehavior.always);
    expect(field.filled, isTrue);
    expect((field.enabledBorder! as OutlineInputBorder).borderSide.color,
      TripUiStyle.border);
    expect((field.focusedBorder! as OutlineInputBorder).borderSide.color,
      TripUiStyle.accent);
    expect((field.errorBorder! as OutlineInputBorder).borderSide.color,
      TripUiStyle.danger);
    expect((field.focusedErrorBorder! as OutlineInputBorder).borderSide.color,
      TripUiStyle.danger);
  });

  test('grouped sections use white surfaces and subtle borders', () {
    final card = TripUiStyle.card();
    expect(card.color, Colors.white);
    expect(card.border, isNotNull);
    expect((card.border! as Border).top.color, TripUiStyle.border);
    expect(card.borderRadius, BorderRadius.circular(16));
  });
}
