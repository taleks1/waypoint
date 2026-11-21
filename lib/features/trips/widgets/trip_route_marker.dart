import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

/// Route labels are calculated from the displayed stop order. They never
/// change the saved itinerary or trigger a map/routing API request.
enum TripRouteStopRole { start, stop, finish, single, gps }

class TripRouteStopLabel {
  const TripRouteStopLabel(this.text, this.role);
  final String text;
  final TripRouteStopRole role;
}

class TripRouteMarkerLabels {
  const TripRouteMarkerLabels._();

  static const gps = TripRouteStopLabel('START', TripRouteStopRole.gps);

  static TripRouteStopLabel forStop({
    required int index,
    required int count,
    required bool selectedDay,
    required bool startsAtGps,
  }) {
    assert(index >= 0 && index < count);
    final number = index + 1;
    if (!selectedDay) {
      return TripRouteStopLabel('$number', TripRouteStopRole.stop);
    }
    if (count == 1 && !startsAtGps) {
      return const TripRouteStopLabel(
        'START · FINISH', TripRouteStopRole.single);
    }
    if (index == 0 && !startsAtGps) {
      return TripRouteStopLabel('START $number', TripRouteStopRole.start);
    }
    if (index == count - 1) {
      return TripRouteStopLabel('$number FINISH', TripRouteStopRole.finish);
    }
    return TripRouteStopLabel('$number', TripRouteStopRole.stop);
  }

  static Color color(TripRouteStopRole role, Color stopColor) => switch (role) {
    TripRouteStopRole.start || TripRouteStopRole.gps ||
    TripRouteStopRole.single => const Color(0xFF18845D),
    TripRouteStopRole.finish => const Color(0xFF16425B),
    TripRouteStopRole.stop => stopColor,
  };

  static double width(String label) =>
      (label.length * 8.0 + 22).clamp(38.0, 152.0).toDouble();
}

class TripRouteMarkerGraphic extends StatelessWidget {
  const TripRouteMarkerGraphic({
    super.key,
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  static const double height = 46;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(TripRouteMarkerLabels.width(label), height),
    painter: _RoutePinPainter(label, color),
  );

  /// Generate text-labelled Google pins locally from the same painter as
  /// OpenStreetMap. This makes zero API requests.
  static Future<gm.BitmapDescriptor> googleBitmap({
    required String label,
    required Color color,
  }) async {
    const pixelRatio = 3.0;
    final width = TripRouteMarkerLabels.width(label);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    _RoutePinPainter(label, color).paint(canvas, Size(width, height));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (width * pixelRatio).ceil(), (height * pixelRatio).ceil());
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Unable to render map marker.');
      return gm.BitmapDescriptor.bytes(
        data.buffer.asUint8List(), imagePixelRatio: pixelRatio);
    } finally {
      image.dispose();
      picture.dispose();
    }
  }
}

class _RoutePinPainter extends CustomPainter {
  const _RoutePinPainter(this.label, this.color);

  final String label;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(1.5, 1.5, size.width - 3, size.height - 12),
      const Radius.circular(12),
    );
    final pointer = Path()
      ..moveTo(size.width / 2 - 6, size.height - 13)
      ..lineTo(size.width / 2, size.height - 2)
      ..lineTo(size.width / 2 + 6, size.height - 13)
      ..close();
    canvas.drawShadow(pointer, Colors.black38, 2.5, false);
    canvas.drawRRect(body, Paint()..color = color);
    canvas.drawPath(pointer, Paint()..color = color);
    canvas.drawRRect(
      body, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final text = TextPainter(
      text: TextSpan(text: label,
        style: const TextStyle(color: Colors.white,
          fontSize: 12, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: size.width - 12);
    text.paint(canvas, Offset(
      (size.width - text.width) / 2,
      (size.height - 12 - text.height) / 2,
    ));
    text.dispose();
  }

  @override
  bool shouldRepaint(covariant _RoutePinPainter oldDelegate) =>
      oldDelegate.label != label || oldDelegate.color != color;
}
