import 'package:flutter/material.dart';

import '../../auth/screens/register_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const teal = Color(0xFF087E8B);
  static const ink = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  final _controller = PageController();
  int _page = 0;

  static const _pages = [
    (
      image: 'assets/images/3.png',
      title: 'Every trip starts with a plan.',
      description: 'Build your itinerary and keep every detail of your journey in one place.',
    ),
    (
      image: 'assets/images/4.jpg',
      title: 'Discover places worth exploring.',
      description: 'Find new destinations, save your favorites and make every day your own.',
    ),
    (
      image: 'assets/images/5.jpg',
      title: 'Better journeys, together.',
      description: 'Share your plans, invite your friends and enjoy the adventure.',
    ),
  ];

  bool get _last => _page == _pages.length - 1;

  void _finish() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  void _next() {
    if (_last) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 16, 12),
                child: Row(children: [
                  const Text('waypoint', style: TextStyle(
                    color: ink, fontSize: 25, fontWeight: FontWeight.w800,
                    letterSpacing: -1)),
                  const Spacer(),
                  if (!_last)
                    TextButton(onPressed: _finish,
                      style: TextButton.styleFrom(foregroundColor: muted),
                      child: const Text('Skip'))
                  else
                    const SizedBox(height: 48),
                ]),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    return LayoutBuilder(builder: (context, constraints) =>
                      SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: SizedBox(
                                width: double.infinity,
                                height: (constraints.maxHeight * .60)
                                  .clamp(100.0, 400.0).toDouble(),
                                child: Image.asset(page.image, fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const ColoredBox(
                                    color: Color(0xFFDCEFF1))),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(page.title, style: const TextStyle(
                              color: ink, fontSize: 29, height: 1.12,
                              letterSpacing: -.8, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            Text(page.description, style: const TextStyle(
                              color: muted, fontSize: 15, height: 1.5)),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            height: 6, width: i == _page ? 24 : 7,
                            decoration: BoxDecoration(
                              color: i == _page ? teal : const Color(0xFFD7E7EB),
                              borderRadius: BorderRadius.circular(5)),
                          ),
                      ]),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: teal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 50),
                        shape: const StadiumBorder()),
                      child: Text(_last ? 'Get started' : 'Continue',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
