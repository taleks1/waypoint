import 'package:flutter/material.dart';

import '../../auth/screens/login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const Color teal = Color(0xFF64754A);
  static const Color darkTeal = Color(0xFF283C32);
  static const Color cream = Color(0xFFF5F1E8);
  static const Color gold = Color(0xFFD4A373);
  static const Color mutedText = Color(0xFF6A7665);

  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<Map<String, String>> _pages = [
    {
      'title': 'Every trip starts with a plan.',
      'description': 'Create your trips, organize your itinerary and keep all your travel plans in one place.',
      'image': 'assets/images/3.png',
    },
    {
      'title': 'Discover places worth exploring.',
      'description': 'Find exciting destinations, explore real places and uncover attractions you won’t want to miss.',
      'image': 'assets/images/4.jpg',
    },
    {
      'title': 'Your journey, thoughtfully planned.',
      'description': 'From your first idea to your final destination, bring your plans together and enjoy every moment of the journey.',
      'image': 'assets/images/5.jpg',
    },
  ];

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _finishOnboarding();
    }
  }

  void _finishOnboarding() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final screenHeight = constraints.maxHeight;

            return Column(
              children: [
                // Brand header
                Padding(
                  padding: const EdgeInsets.only(top: 15, left: 20, right: 20),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: darkTeal,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'WAYPOINT',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Swipeable pages
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _pages.length,
                    onPageChanged: (index) {
                      setState(() {
                        _currentPage = index;
                      });
                    },
                    itemBuilder: (context, index) {
                      final page = _pages[index];

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          children: [
                            SizedBox(height: screenHeight * 0.035),

                            // Destination photo with arch-inspired frame
                            Expanded(
                              flex: 11,
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: 0.76,
                                  child: Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: darkTeal,
                                      borderRadius: BorderRadius.circular(115),
                                      boxShadow: [
                                        BoxShadow(
                                          color: darkTeal.withValues(
                                            alpha: 0.10,
                                          ),
                                          blurRadius: 22,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(108),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Image.asset(
                                            page['image']!,
                                            fit: BoxFit.cover,
                                            errorBuilder:
                                                (context, error, stackTrace) {
                                                  return Container(
                                                    color: teal,
                                                    child: const Icon(
                                                      Icons.landscape_rounded,
                                                      size: 70,
                                                      color: cream,
                                                    ),
                                                  );
                                                },
                                          ),

                                          // Soft image overlay
                                          const DecoratedBox(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  Color(0x12000000),
                                                  Colors.transparent,
                                                  Color(0x22000000),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            SizedBox(height: screenHeight * 0.045),

                            // Text section
                            Expanded(
                              flex: 5,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  Text(
                                    page['title']!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: darkTeal,
                                      fontSize: 25,
                                      height: 1.2,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.7,
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                    ),
                                    child: Text(
                                      page['description']!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: mutedText,
                                        fontSize: 13,
                                        height: 1.7,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Bottom navigation: Skip, page dots and Next/Login
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 65,
                        child: TextButton(
                          onPressed: _finishOnboarding,
                          style: TextButton.styleFrom(
                            foregroundColor: mutedText,
                            padding: EdgeInsets.zero,
                          ),
                          child: const Text(
                            'Skip',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),

                      const Spacer(),

                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(_pages.length, (index) {
                          final isSelected = index == _currentPage;

                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOut,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: isSelected ? 19 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? teal
                                  : const Color(0xFFD6DBCE),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          );
                        }),
                      ),

                      const Spacer(),

                      SizedBox(
                        width: 78,
                        child: TextButton(
                          onPressed: _nextPage,
                          style: TextButton.styleFrom(
                            foregroundColor: darkTeal,
                            padding: EdgeInsets.zero,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                _currentPage == _pages.length - 1
                                    ? 'Login'
                                    : 'Next',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                _currentPage == _pages.length - 1
                                    ? Icons.login_rounded
                                    : Icons.arrow_forward_rounded,
                                size: 16,
                                color: gold,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
