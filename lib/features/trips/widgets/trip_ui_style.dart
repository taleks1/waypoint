import 'package:flutter/material.dart';

import '../../../shared/widgets/waypoint_form_style.dart';

/// Shared, restrained Ocean Breeze styling for the trip workspace.
/// Inspired by clean grouped-list UI, without changing trip functionality.
class TripUiStyle {
  const TripUiStyle._();

  static const background = Color(0xFFF8FAFB);
  static const surface = Colors.white;
  static const ink = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const accent = Color(0xFF087E8B);
  static const border = Color(0xFFE0E8EC);
  static const soft = Color(0xFFF5F8FA);
  static const danger = Color(0xFFD83232);

  static BoxDecoration card({double radius = 16}) => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: border),
  );

  static OutlineInputBorder outline({Color color = border, double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  static InputDecoration field(String label) =>
      WaypointFormStyle.field(label).copyWith(counterText: '');
}
