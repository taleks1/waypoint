import 'package:flutter/material.dart';

import 'onboarding_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  static const Color teal = Color(0xFF176873);
  static const Color darkTeal = Color(0xFF123F46);
  static const Color cream = Color(0xFFF8F5EC);
  static const Color gold = Color(0xFFC99A45);

  late final AnimationController _arrowController;

  double _goOffset = 0;
  bool _isOpening = false;

  @override
  void initState() {
    super.initState();

    // Postojano, nezno dvizhenje na strelkite.
    _arrowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _arrowController.dispose();
    super.dispose();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_isOpening) return;

    setState(() {
      // Krugcheto se dvizhi nagore, no ostanuva vo ovalot.
      _goOffset = (_goOffset + details.delta.dy).clamp(-85.0, 0.0);
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_isOpening) return;

    if (_goOffset < -60) {
      setState(() {
        _isOpening = true;
      });

      Future.delayed(const Duration(milliseconds: 250), () {
        if (!mounted) return;

        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const OnboardingScreen()))
            .then((_) {
              if (!mounted) return;

              setState(() {
                _isOpening = false;
                _goOffset = 0;
              });
            });
      });
    } else {
      // Ako ne e povlecheno dovolno, se vrakja nazad.
      setState(() {
        _goOffset = 0;
      });
    }
  }

  Widget _buildArrow(double opacity, double extraOffset) {
    return AnimatedBuilder(
      animation: _arrowController,
      builder: (context, child) {
        final movement = -6.0 * _arrowController.value;

        return Transform.translate(
          offset: Offset(0, movement + extraOffset),
          child: Opacity(
            opacity: opacity * (0.65 + 0.35 * _arrowController.value),
            child: child,
          ),
        );
      },
      child: const Icon(
        Icons.keyboard_arrow_up_rounded,
        size: 29,
        color: Colors.white,
      ),
    );
  }

  void _openOnboarding(BuildContext context) {
    if (_isOpening) return;

    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const OnboardingScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/images/1.jpg', fit: BoxFit.cover),
          // Gradient overlay vrz slikata.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x22000000),
                  Colors.transparent,
                  Color(0x55000000),
                  Color(0xAA123F46),
                ],
                stops: [0.0, 0.35, 0.65, 1.0],
              ),
            ),
          ),

          // Welcome naslov.
          Positioned(
            top: MediaQuery.of(context).size.height * 0.18,
            left: 20,
            right: 20,
            child: const Column(
              children: [
                Text(
                  'Explore the World\nYour Way',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: 14),
                Text(
                  'Discover new places.\nPlan unforgettable journeys.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),

          // Animirani Go indikator.
          Positioned(
            bottom: 28,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 94,
                padding: const EdgeInsets.fromLTRB(8, 24, 8, 16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildArrow(0.5, 0),
                    _buildArrow(1.0, 0),
                    const SizedBox(height: 8),

                    // Swipe-ot raboti samo vrz krugcheto Go.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: _handleDragUpdate,
                      onVerticalDragEnd: _handleDragEnd,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOutCubic,
                        transform: Matrix4.translationValues(0, _goOffset, 0),
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: cream,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: _goOffset < 0 ? 0.22 : 0.10,
                              ),
                              blurRadius: _goOffset < 0 ? 20 : 10,
                              offset: Offset(0, _goOffset < 0 ? 8 : 4),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'Go',
                          style: TextStyle(
                            color: darkTeal,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Waypoint branding.
          Positioned(
            top: 20,
            left: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: darkTeal.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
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
        ],
      ),
    );
  }
}
