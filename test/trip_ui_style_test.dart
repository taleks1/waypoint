import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waypoint/features/trips/widgets/trip_ui_style.dart';
import 'package:waypoint/shared/widgets/waypoint_form_style.dart';

void main() {
  test('trip forms keep fixed labels and underlined error states', () {
    final field = TripUiStyle.field('Trip name *');
    expect(field.labelText, 'Trip name *');
    expect(field.floatingLabelBehavior, FloatingLabelBehavior.always);
    expect(field.filled, isFalse);
    expect((field.enabledBorder! as UnderlineInputBorder).borderSide.color,
      WaypointFormStyle.line);
    expect((field.focusedBorder! as UnderlineInputBorder).borderSide.color,
      TripUiStyle.accent);
    expect((field.errorBorder! as UnderlineInputBorder).borderSide.color,
      TripUiStyle.danger);
    expect((field.focusedErrorBorder! as UnderlineInputBorder).borderSide.color,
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
