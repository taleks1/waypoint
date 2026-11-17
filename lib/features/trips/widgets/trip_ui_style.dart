import 'package:flutter/material.dart';

/// Shared, restrained Ocean Breeze styling for the trip workspace.
/// Inspired by clean grouped-list UI, without changing trip functionality.
class TripUiStyle {
  const TripUiStyle._();

  static const background = Color(0xFFF0F7FA);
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

  static InputDecoration field(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: true,
    fillColor: surface,
    counterText: '',
    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    border: outline(),
    enabledBorder: outline(),
    focusedBorder: outline(color: accent, width: 1.6),
    disabledBorder: outline(),
    errorBorder: outline(color: danger, width: 1.6),
    focusedErrorBorder: outline(color: danger, width: 2),
    labelStyle: const TextStyle(color: muted, fontSize: 13),
  );
}
