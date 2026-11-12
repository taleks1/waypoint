import 'package:flutter/material.dart';

import '../../../shared/widgets/waypoint_background.dart';
import '../../auth/screens/login_screen.dart';
import 'onboarding_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);

  void _openOnboarding(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const OnboardingScreen()),
    );
  }

  void _openLogin(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final imageHeight = (constraints.maxHeight * 0.48)
                .clamp(260.0, 440.0)
                .toDouble();

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.explore_rounded, size: 30, color: teal),
                      SizedBox(width: 8),
                      Text(
                        'waypoint',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: darkTeal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: SizedBox(
                      height: imageHeight,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(WaypointBackground.imageAsset, fit: BoxFit.cover),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x00000000),
                                  Color(0x30000000),
                                  Color(0xDD123F46),
                                ],
                                stops: [0, 0.45, 1],
                              ),
                            ),
                          ),
                          const Positioned(
                            left: 24,
                            right: 24,
                            bottom: 28,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Every trip,\nbeautifully planned.',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 31,
                                    height: 1.12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.8,
                                  ),
                                ),
                                SizedBox(height: 10),
                                Text(
                                  'Discover places, plan every day and keep your journey together.',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 23),
                  const Text(
                    'All your travel plans in one place',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: darkTeal,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your itinerary, map, saved places and travel details — organized your way.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF657575),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: () => _openOnboarding(context),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Get started'),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => _openLogin(context),
                    child: const Text('I already have an account'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
