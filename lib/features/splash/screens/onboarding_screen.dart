import 'package:flutter/material.dart';

import '../../auth/screens/register_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _background = Color(0xFFF0F7FA);
  static const _muted = Color(0xFF527487);
  final _controller = PageController();
  int _page = 0;

  static const _pages = [
    (
      'assets/images/3.png',
      'Make every trip your own.',
      'Organize your itinerary, reservations and travel plans in one place.',
    ),
    (
      'assets/images/4.jpg',
      'Find your next favorite place.',
      'Discover destinations, local favorites and experiences worth remembering.',
    ),
    (
      'assets/images/5.jpg',
      'Travel with a little more ease.',
      'Plan smarter, share your journey and enjoy the moments that matter.',
    ),
  ];

  void _finish() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  void _next() {
    if (_page == _pages.length - 1) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Text(
                        'waypoint',
                        style: TextStyle(
                          color: _teal,
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const Spacer(),
                      if (!last)
                        TextButton(
                          onPressed: _finish,
                          child: const Text('Skip'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      itemCount: _pages.length,
                      onPageChanged: (index) => setState(() => _page = index),
                      itemBuilder: (context, index) {
                        final (image, title, description) = _pages[index];
                        return LayoutBuilder(
                          builder: (context, constraints) {
                            return SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(28),
                                    child: SizedBox(
                                      width: double.infinity,
                                      height: (constraints.maxHeight * 0.64)
                                          .clamp(120.0, 460.0)
                                          .toDouble(),
                                      child: Image.asset(
                                        image,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stack) =>
                                            const ColoredBox(color: _teal),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      color: _dark,
                                      fontSize: 32,
                                      height: 1.1,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    description,
                                    style: const TextStyle(
                                      color: _muted,
                                      fontSize: 15,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_pages.length, (index) {
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: index == _page ? 24 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: index == _page
                              ? _teal
                              : const Color(0xFFD1E1E8),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _next,
                    child: Text(last ? 'Get started' : 'Next'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
