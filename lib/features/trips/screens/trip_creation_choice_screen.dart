import 'package:flutter/material.dart';

import 'ai_trip_planner_screen.dart';
import 'create_trip_screen.dart';

class TripCreationChoiceScreen extends StatelessWidget {
  const TripCreationChoiceScreen({super.key});

  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);

  Widget _card(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required bool ai,
    required VoidCallback onTap,
  }) {
    final foreground = ai ? Colors.white : _dark;
    return Material(
      color: ai ? _dark : Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(19),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: ai ? Colors.white12 : const Color(0xFFD7EDF1),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  icon,
                  color: ai ? const Color(0xFFFFB86B) : _teal,
                  size: 26,
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: ai ? const Color(0xFFD7EDF1) : _muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: ai ? Colors.white : _teal,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF8FAFB),
    appBar: AppBar(
      backgroundColor: const Color(0xFFF8FAFB),
      foregroundColor: _dark,
      title: const Text(
        'Create Trip',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              width: double.infinity,
              height: 220,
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
                        stops: [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 20,
                    right: 20,
                    bottom: 20,
                    child: Text(
                      'Your next adventure starts here',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'How would you like to plan your trip?',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 15),
          ),
          const SizedBox(height: 28),
          _card(
            context,
            title: 'Plan it myself',
            subtitle: 'Build your trip step by step, your way.',
            icon: Icons.map_outlined,
            ai: false,
            onTap: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const CreateTripScreen()),
            ),
          ),
          const SizedBox(height: 14),
          _card(
            context,
            title: 'Plan with AI',
            subtitle: 'Describe your ideal trip and get a personalized starting point.',
            icon: Icons.auto_awesome_rounded,
            ai: true,
            onTap: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const AiTripPlannerScreen()),
            ),
          ),
        ],
      ),
    ),
  );
}
