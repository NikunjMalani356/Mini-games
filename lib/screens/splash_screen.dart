import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/cloud.dart';
import '../core/draw.dart';
import '../core/fonts.dart';
import 'home_screen.dart';

/// The first screen: the name of the app at the top and a bar at the bottom that
/// fills while Firebase and the sounds load. Then the menu fades in.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  /// Long enough to see the title, and never longer than [_atMost] seconds,
  /// however slow the phone is. What is still loading then goes on in the menu.
  static const _atLeast = 1.9, _atMost = 4.5;

  late final AnimationController _clock;
  bool _cloud = false, _left = false;
  double _bar = 0, _last = 0;

  double get _time => (_clock.lastElapsedDuration?.inMicroseconds ?? 0) / 1e6;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: const Duration(minutes: 1))
      ..addListener(_tick)
      ..forward();
    Cloud.init().whenComplete(() => _cloud = true);
    Sound.init();
  }

  void _tick() {
    final now = _time, dt = min(now - _last, .05);
    _last = now;
    final loaded = now >= _atMost ? 1.0 : (_cloud ? .4 : 0) + Sound.loaded * .6;
    // Follows what is really loaded, but glides instead of jumping.
    final goal = min(loaded, easeInOut(now / _atLeast) * .25 + clamp01(now / _atLeast) * .75);
    _bar = max(_bar, _bar + (goal - _bar) * min(1, dt * 9));
    if (goal >= 1 && _bar > .985 && !_left) {
      _left = true;
      _bar = 1;
      Timer(const Duration(milliseconds: 180), _leave);
    }
  }

  void _leave() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, a, b) => const HomeScreen(),
      transitionsBuilder: (_, a, b, child) => FadeTransition(opacity: a, child: child),
    ));
    // Privacy questions and ads come over the menu, not over this screen.
    Cloud.start();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: Semantics(
          label: 'Mini Games is loading',
          child: CustomPaint(size: Size.infinite, painter: _SplashPainter(this, Listenable.merge([_clock, Fonts.changed]))),
        ),
      );
}

class _SplashPainter extends CustomPainter {
  _SplashPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _SplashScreenState s;

  @override
  void paint(Canvas c, Size size) {
    // The title in the style of the menu cards: one color and a short line.
    final em = min(size.width * .098, 58.0), y = size.height * .19;
    final title = TextPainter(
      text: TextSpan(
          text: 'MINI GAMES',
          style: TextStyle(fontFamily: Fonts.family(FontWeight.w900), fontWeight: FontWeight.w900, fontSize: em, height: 1, letterSpacing: em * .01, color: Pal.ink)),
      textDirection: TextDirection.ltr,
    )..layout();
    title.paint(c, Offset((size.width - title.width) / 2, y - title.height / 2));
    rr(c, Rect.fromCenter(center: Offset(size.width / 2, y + em * .86), width: em * 1.7, height: em * .17), em, const Color(0xFFFFB31A));
    _loader(c, Rect.fromCenter(center: Offset(size.width / 2, size.height * .88), width: min(size.width * .6, 360), height: size.width > 600 ? 20 : 16));
  }

  /// A capsule like the counters on the menu, filling from the left.
  void _loader(Canvas c, Rect r) {
    final round = Radius.circular(r.height), inner = RRect.fromRectAndRadius(r.deflate(r.height * .16), round);
    c.drawRRect(RRect.fromRectAndRadius(r, round), fill(Pal.ink));
    c.drawRRect(inner, fill(Colors.white));
    if (s._bar <= .004) return;
    final h = inner.height, w = h + (inner.width - h) * s._bar;
    c.save();
    c.clipRRect(inner);
    final f = Rect.fromLTWH(inner.left, inner.top, w, h);
    c.drawRRect(RRect.fromRectAndRadius(f, round), fill(const Color(0xFFFFB31A)));
    c.drawRRect(RRect.fromLTRBR(f.left + h * .35, f.top + h * .18, f.right - h * .35, f.top + h * .4, round), fill(alpha(Colors.white, .5)));
    c.restore();
  }

  @override
  bool shouldRepaint(_SplashPainter old) => true;
}
