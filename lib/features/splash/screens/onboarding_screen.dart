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
      image: 'assets/images/11.jpg',
      title: 'Your journey, beautifully planned.',
      description: 'Create personalized itineraries, organize your reservations and manage every detail of your trip with ease.',
    ),
    (
      image: 'assets/images/12.jpg',
      title: 'Discover more. Experience more.',
      description: 'Explore new destinations, uncover hidden gems and save the places you dream of visiting.',
    ),
    (
      image: 'assets/images/13.jpg',
      title: 'Great journeys are better shared.',
      description: 'Plan with your favorite people, share itineraries, split expenses and create unforgettable memories together.',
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
                child: Row(
                  children: [
                    const Text(
                      'waypoint',
                      style: TextStyle(
                        color: ink,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                    const Spacer(),
                    if (!_last)
                      TextButton(
                        onPressed: _finish,
                        style: TextButton.styleFrom(foregroundColor: muted),
                        child: const Text('Skip'),
                      )
                    else
                      const SizedBox(height: 48),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    return LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(30),
                              child: SizedBox(
                                width: double.infinity,
                                height: (constraints.maxHeight * .64)
                                    .clamp(100.0, 400.0)
                                    .toDouble(),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.asset(
                                      page.image,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const ColoredBox(
                                            color: Color(0xFFDCEFF1),
                                          ),
                                    ),
                                    const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: RadialGradient(
                                          center: Alignment.center,
                                          radius: 0.65,
                                          colors: [
                                            Color(0x00000000),
                                            Color(0x00000000),
                                            Color(0x6016425B),
                                          ],
                                          stops: [0.0, 0.40, 1.0],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              page.title,
                              style: const TextStyle(
                                color: ink,
                                fontSize: 32,
                                height: 1.1,
                                letterSpacing: -.8,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              page.description,
                              style: const TextStyle(
                                color: muted,
                                fontSize: 15,
                                height: 1.5,
                              ),
                            ),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            height: 6,
                            width: i == _page ? 24 : 7,
                            decoration: BoxDecoration(
                              color: i == _page
                                  ? teal
                                  : const Color(0xFFD7E7EB),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: teal,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 50),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        _last ? 'Get started' : 'Continue',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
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
