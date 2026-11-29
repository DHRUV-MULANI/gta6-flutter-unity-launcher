import 'dart:async';

import 'package:flutter/material.dart';

/// Short cinematic hand-off between the title screen and the embedded Unity
/// world. It gives the native library time to attach while the player sees a
/// slow Vice City reveal instead of a hard cut.
class Gta6CinematicIntro extends StatefulWidget {
  const Gta6CinematicIntro({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<Gta6CinematicIntro> createState() => _Gta6CinematicIntroState();
}

class _Gta6CinematicIntroState extends State<Gta6CinematicIntro>
    with TickerProviderStateMixin {
  late final AnimationController _reveal;
  late final Animation<double> _fade;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..forward();
    _fade = CurvedAnimation(parent: _reveal, curve: Curves.easeInOutCubic);
    _timer = Timer(const Duration(milliseconds: 3100), widget.onDone);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _timer?.cancel();
        widget.onDone();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: AnimatedBuilder(
          animation: _fade,
          builder: (context, _) {
            final t = _fade.value;
            return Stack(
              fit: StackFit.expand,
              children: [
                Opacity(
                  opacity: 0.25 + 0.75 * t,
                  child: Image.asset(
                    'assets/gta6_menu/vice-city-hi-res-artwork.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xE5080710),
                        Color(0x66100810),
                        Color(0xF5080710),
                      ],
                      stops: [0.0, 0.48, 1.0],
                    ),
                  ),
                ),
                Center(
                  child: Transform.scale(
                    scale: 0.82 + 0.18 * t,
                    child: Opacity(
                      opacity: t,
                      child: Image.asset(
                        'assets/gta6_menu/gta6_logo_best.png',
                        width: MediaQuery.sizeOf(context).width * 0.52,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: MediaQuery.sizeOf(context).height * 0.14,
                  child: Opacity(
                    opacity: t,
                    child: Column(
                      children: [
                        const Text(
                          'WELCOME BACK TO VICE CITY',
                          style: TextStyle(
                            color: Color(0xFFFFD15C),
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          width: 260,
                          height: 3,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: t,
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFF4E28),
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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
