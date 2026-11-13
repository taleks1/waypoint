import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Small vector travel illustration, rendered locally without network assets.
class TripPlanningIllustration extends StatelessWidget {
  const TripPlanningIllustration({super.key, this.animated = false});
  final bool animated;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 222,
    child: Center(child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
      width: 290, height: 222,
      child: Stack(alignment: Alignment.center, children: [
        const Positioned.fill(child: CustomPaint(painter: _GlobePainter())),
        const Positioned(top: 35, left: 47, child: _Pin(color: Color(0xFFFFB86B))),
        const Positioned(top: 71, right: 36, child: _Pin(color: Color(0xFF087E8B))),
        const Positioned(bottom: 32, left: 77, child: _Pin(color: Color(0xFF16425B))),
        Positioned(top: 10, right: 65, child: Transform.rotate(
          angle: -math.pi / 7,
          child: Container(
            width: 43, height: 43,
            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: const Color(0xFF16425B).withValues(alpha: .12),
                blurRadius: 16, offset: const Offset(0, 5))]),
            child: const Icon(Icons.flight_takeoff_rounded, color: Color(0xFF087E8B), size: 24),
          ),
        )),
        if (animated)
          const Positioned(bottom: 0, child: SizedBox(width: 92,
            child: LinearProgressIndicator(color: Color(0xFF087E8B),
              backgroundColor: Color(0xFFD7EDF1), borderRadius: BorderRadius.all(Radius.circular(5))))),
      ]),
    ))),
  );
}

class _Pin extends StatelessWidget {
  const _Pin({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 36, height: 36,
    decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: color.withValues(alpha: .18), blurRadius: 10,
        offset: const Offset(0, 4))]),
    child: Icon(Icons.location_on_rounded, color: color, size: 24),
  );
}

class _GlobePainter extends CustomPainter {
  const _GlobePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const radius = 84.0;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(center.translate(0, 5), radius + 10,
      Paint()..color = const Color(0xFFBBDDE4).withValues(alpha: .45));
    canvas.drawCircle(center, radius, Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFFBDE4E8), Color(0xFF78BCC5), Color(0xFF4199A7)],
    ).createShader(rect));
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    final grid = Paint()..color = Colors.white.withValues(alpha: .6)
      ..style = PaintingStyle.stroke..strokeWidth = 1.2;
    canvas.drawOval(Rect.fromCenter(center: center, width: 84, height: 168), grid);
    canvas.drawOval(Rect.fromCenter(center: center, width: 144, height: 168), grid);
    canvas.drawLine(center.translate(-radius, 0), center.translate(radius, 0), grid);
    for (final dy in [-39.0, 39.0]) {
      canvas.drawArc(Rect.fromCenter(center: center.translate(0, dy), width: 168, height: 32),
        0, math.pi * 2, false, grid);
    }
    canvas.restore();
    final orbit = Path()..moveTo(34, 68)..cubicTo(62, -4, 220, 26, 258, 110)
      ..cubicTo(285, 172, 146, 221, 62, 174);
    final line = Paint()..color = const Color(0xFF087E8B).withValues(alpha: .75)
      ..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round;
    for (final metric in orbit.computeMetrics()) {
      for (double at = 0; at < metric.length; at += 11) {
        canvas.drawPath(metric.extractPath(at, math.min(at + 5, metric.length)), line);
      }
    }
  }
  @override
  bool shouldRepaint(covariant _GlobePainter oldDelegate) => false;
}
