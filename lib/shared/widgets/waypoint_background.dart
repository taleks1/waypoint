import 'package:flutter/material.dart';

/// The welcome-screen travel photograph, used as the shared app canvas.
/// A white base and reduced image opacity keep text and controls readable.
class WaypointBackground extends StatelessWidget {
  const WaypointBackground({super.key, required this.child});

  final Widget child;

  static const String imageAsset = 'assets/images/1.jpg';

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        image: DecorationImage(
          image: AssetImage(imageAsset),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          opacity: 0.28,
        ),
      ),
      child: child,
    );
  }
}
