import 'package:flutter/material.dart';

/// Calm travel-ticket visual shared by trip creation and AI planning.
/// A clean route illustration replaces the previous globe drawing.
class TripPlanningIllustration extends StatelessWidget {
  const TripPlanningIllustration({super.key, this.animated = false});

  final bool animated;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 198,
    child: Center(child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 320, height: 180,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            top: 10, bottom: 6,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 17, 20, 15),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white, Color(0xFFE8F5F6)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFCFDFE4)),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF16425B).withValues(alpha: .07),
                    blurRadius: 18, offset: const Offset(0, 7)),
                ],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.luggage_outlined,
                    color: Color(0xFF087E8B), size: 20),
                  SizedBox(width: 7),
                  Text('WAYPOINT TRAVEL PLANNER',
                    style: TextStyle(color: Color(0xFF527487),
                      letterSpacing: 1.1, fontSize: 9,
                      fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 17),
                Row(children: [
                  _Stop(
                    icon: Icons.place_outlined,
                    label: 'Discover',
                    caption: 'Find your places',
                  ),
                  Expanded(child: Column(children: [
                    const Icon(Icons.flight_rounded,
                      color: Color(0xFF087E8B), size: 25),
                    const SizedBox(height: 5),
                    Row(children: [
                      for (var i = 0; i < 8; i++) ...[
                        Expanded(child: Container(
                          height: 2, margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: const Color(0xFFAFD5DC))),
                      ],
                    ]),
                  ])),
                  _Stop(
                    icon: Icons.flag_outlined,
                    label: 'Explore',
                    caption: 'Make it yours',
                  ),
                ]),
                const Spacer(),
                const Row(children: [
                  Icon(Icons.check_circle_outline_rounded,
                    color: Color(0xFF087E8B), size: 15),
                  SizedBox(width: 6),
                  Expanded(child: Text('One trip. All the best moments.',
                    style: TextStyle(color: Color(0xFF16425B),
                      fontSize: 11, fontWeight: FontWeight.w600))),
                ]),
              ]),
            ),
          ),
          Positioned(
            right: 5, top: 0,
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF16425B),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: Colors.white, width: 3)),
              child: const Icon(Icons.auto_awesome_rounded,
                color: Color(0xFFFFD79C), size: 19),
            ),
          ),
          if (animated)
            const Positioned(
              left: 32, right: 32, bottom: 6,
              child: LinearProgressIndicator(
                color: Color(0xFF087E8B),
                backgroundColor: Color(0xFFDCE9ED),
                minHeight: 3,
                borderRadius: BorderRadius.all(Radius.circular(3)),
              ),
            ),
        ]),
      ),
    )),
  );
}

class _Stop extends StatelessWidget {
  const _Stop({required this.icon, required this.label, required this.caption});

  final IconData icon;
  final String label;
  final String caption;

  @override
  Widget build(BuildContext context) => Column(children: [
    Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        color: const Color(0xFFD5EBEF),
        borderRadius: BorderRadius.circular(11)),
      child: Icon(icon, color: const Color(0xFF087E8B), size: 19),
    ),
    const SizedBox(height: 5),
    Text(label, style: const TextStyle(
      color: Color(0xFF16425B), fontSize: 11,
      fontWeight: FontWeight.w800)),
    Text(caption, style: const TextStyle(
      color: Color(0xFF527487), fontSize: 9)),
  ]);
}
