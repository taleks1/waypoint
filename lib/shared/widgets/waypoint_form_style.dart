import 'package:flutter/material.dart';

/// Common visual language for text fields, dropdowns and picker fields.
abstract final class WaypointFormStyle {
  static const accent = Color(0xFF087E8B);
  static const line = Color(0xFFC9D7DC);
  static const muted = Color(0xFF527487);
  static const danger = Color(0xFFD83232);

  static const label = TextStyle(
    color: muted, fontSize: 13, fontWeight: FontWeight.w500,
  );
  static const floatingLabel = TextStyle(
    color: muted, fontSize: 16, fontWeight: FontWeight.w500,
  );
  // Keep the value close to the underline without crowding either edge.
  static const padding = EdgeInsets.fromLTRB(0, 14, 0, 5);
  static const cardPadding = EdgeInsets.fromLTRB(18, 12, 18, 18);
  static const fieldGap = 20.0;
  static const normalBorder = UnderlineInputBorder(
    borderSide: BorderSide(color: line),
  );
  static const focusBorder = UnderlineInputBorder(
    borderSide: BorderSide(color: accent, width: 1.6),
  );
  static const errorBorder = UnderlineInputBorder(
    borderSide: BorderSide(color: danger, width: 1.5),
  );
  static const focusedErrorBorder = UnderlineInputBorder(
    borderSide: BorderSide(color: danger, width: 2),
  );

  static const theme = InputDecorationThemeData(
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: label,
    floatingLabelStyle: floatingLabel,
    filled: false,
    isDense: true,
    contentPadding: padding,
    border: normalBorder,
    enabledBorder: normalBorder,
    disabledBorder: normalBorder,
    focusedBorder: focusBorder,
    errorBorder: errorBorder,
    focusedErrorBorder: focusedErrorBorder,
    errorStyle: TextStyle(color: danger, fontSize: 12),
  );

  /// Explicit state borders keep multiline fields outlined even when the
  /// global input theme uses underlines for standard fields.
  static InputDecoration multiline() => InputDecoration(
    filled: false,
    counterText: '',
    contentPadding: const EdgeInsets.all(12),
    border: _outline(line),
    enabledBorder: _outline(line),
    disabledBorder: _outline(line),
    focusedBorder: _outline(accent, width: 1.6),
    errorBorder: _outline(danger, width: 1.5),
    focusedErrorBorder: _outline(danger, width: 2),
  );

  static OutlineInputBorder _outline(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );

  static InputDecoration field(String label, {
    String? hint,
    String? error,
    Widget? suffix,
    String? helper,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    errorText: error,
    suffixIcon: suffix,
    helperText: helper,
    helperMaxLines: 3,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: WaypointFormStyle.label,
    floatingLabelStyle: floatingLabel,
    filled: false,
    isDense: true,
    contentPadding: padding,
    border: normalBorder,
    enabledBorder: normalBorder,
    disabledBorder: normalBorder,
    focusedBorder: focusBorder,
    errorBorder: errorBorder,
    focusedErrorBorder: focusedErrorBorder,
  );
}
