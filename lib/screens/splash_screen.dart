import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/cloud.dart';
import '../core/draw.dart';
import '../core/fonts.dart';
import '../core/store.dart';
import '../games/sky_planes.dart';
import 'home_screen.dart';
import 'logo.dart';
import 'welcome_screen.dart';

/// The first screen: the name of the app, a colored strip and a short line,
/// and at the bottom a bar that fills while Firebase and the sounds load. Then
/// the menu fades in.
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

  /// Seconds of the entrance of the name. It waits for the font and for slow
  /// pictures, so that no part is skipped.
  double _show = 0;
  static const _shown = 1.1;

  double get _time => (_clock.lastElapsedDuration?.inMicroseconds ?? 0) / 1e6;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this, duration: const Duration(minutes: 1))
      ..addListener(_tick)
      ..forward();
    Cloud.init().whenComplete(() => _cloud = true);
    Sound.init();
    SkyArt.init();
  }

  void _tick() {
    final now = _time, dt = min(now - _last, .05);
    _last = now;
    if (Fonts.changed.value > 0 || now > .6) _show += dt;
    final loaded = now >= _atMost ? 1.0 : (_cloud ? .3 : 0) + Sound.loaded * .6 + SkyArt.loaded * .1;
    // Follows what is really loaded, but glides instead of jumping.
    final goal = min(loaded, easeInOut(now / _atLeast) * .25 + clamp01(now / _atLeast) * .75);
    _bar = max(_bar, _bar + (goal - _bar) * min(1, dt * 9));
    if (goal >= 1 && _bar > .985 && _show > _shown && !_left) {
      _left = true;
      _bar = 1;
      Timer(const Duration(milliseconds: 180), _leave);
    }
  }

  void _leave() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, a, b) => Store.welcomed ? const HomeScreen() : const WelcomeScreen(),
      transitionsBuilder: (_, a, b, child) => FadeTransition(opacity: a, child: child),
    ));
    // Privacy questions and ads come over the menu, not over this screen.
    // A new player reads the terms first; the welcome screen starts them then.
    if (Store.welcomed) Cloud.start();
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
          label: '${Logo.name} is loading',
          child: CustomPaint(size: Size.infinite, painter: _SplashPainter(this, Listenable.merge([_clock, Fonts.changed]))),
        ),
      );
}

class _SplashPainter extends CustomPainter {
  _SplashPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _SplashScreenState s;

  @override
  void paint(Canvas c, Size size) {
    final em = Logo.unit(size.width), y = size.height * Logo.splashAt, x = size.width / 2;
    // Name, strip and line come together: they fade in and rise a little.
    final t = clamp01(s._show / 1.0);
    if (t > 0) {
      final whole = Rect.fromLTRB(0, y - em * 1.2, size.width, y + em * 1.8);
      if (t < 1) c.saveLayer(whole, Paint()..color = Color.fromRGBO(0, 0, 0, easeInOut(t)));
      c.save();
      c.translate(x, y + em * .3 * (1 - easeOut(t)));
      c.scale(.96 + .04 * easeOut(t));
      Logo.paint(c, em);
      c.restore();
      if (t < 1) c.restore();
    }
    final wide = min(size.width * .6, 360.0), high = em * .48, low = size.height * .88;
    final bar = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, low), width: wide, height: high), Radius.circular(high));
    c.drawRRect(bar, fill(const Color(0xFFE9EBF3)));
    // The number is dark on the empty part and white on the full part.
    void number(Color color) {
      final t = Logo.text('${(min(1, s._bar) * 100).round()}%', high * .68, high * .02, color);
      t.paint(c, Offset(x - t.width / 2, low - t.height * .5));
    }

    number(Logo.color);
    if (s._bar > .004) {
      final full = RRect.fromLTRBR(bar.left, bar.top, bar.left + high + (wide - high) * min(1, s._bar), bar.bottom, Radius.circular(high));
      c.drawRRect(full, fill(const Color(0xFF43E04F)));
      c.save();
      c.clipRRect(full);
      number(Colors.white);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_SplashPainter old) => true;
}
