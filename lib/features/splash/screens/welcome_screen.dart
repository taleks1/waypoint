import 'package:flutter/material.dart';

import '../../auth/screens/login_screen.dart';
import 'onboarding_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const Color darkTeal = Color(0xFF16425B);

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
      backgroundColor: Colors.white,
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
                          Image.asset('assets/images/6.jpg', fit: BoxFit.cover),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x00000000),
                                  Color(0x30000000),
                                  Color(0xDD16425B),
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
                                  'Explore the world.',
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
                                  'With every trip, a new chapter of your story unfolds.',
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
                    'From your first idea to your next adventure, everything you need is right here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF527487),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: () => _openOnboarding(context),
                    style: FilledButton.styleFrom(shape: const StadiumBorder()),
                    child: const Text('Get started'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => _openLogin(context),
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                    ),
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
