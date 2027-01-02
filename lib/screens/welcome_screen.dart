import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../core/cloud.dart';
import '../core/draw.dart';
import '../core/fonts.dart';
import '../core/store.dart';
import 'home_screen.dart';
import 'logo.dart';
import 'ui.dart';

/// Only for a new player, after the first screen: a greeting, the terms and the
/// privacy policy. It comes until CONTINUE has been pressed once.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with SingleTickerProviderStateMixin {
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  late final _terms = TapGestureRecognizer()..onTap = Cloud.openTerms;
  late final _privacy = TapGestureRecognizer()..onTap = Cloud.openPrivacy;
  bool _left = false;

  void _go() {
    if (_left) return;
    _left = true;
    Store.welcomed = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, a, b) => const HomeScreen(),
      transitionsBuilder: (_, a, b, child) => FadeTransition(opacity: a, child: child),
    ));
    Cloud.start();
  }

  @override
  void dispose() {
    _enter.dispose();
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  /// Fades in and rises a little, from [from] to 1 of the entrance.
  Widget _come(double from, Widget child) => AnimatedBuilder(
        animation: _enter,
        child: child,
        builder: (_, child) {
          final t = easeOut((_enter.value - from) / (1 - from));
          return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child));
        },
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), em = Logo.unit(size.width), text = min(size.width * .056, 32.0);
    final link = TextStyle(color: Pal.blue, fontFamily: Fonts.family(FontWeight.w800), fontWeight: FontWeight.w800);
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(fit: StackFit.expand, children: [
        const RepaintBoundary(child: CustomPaint(painter: _ScenePainter())),
        CustomPaint(painter: _LogoPainter(Listenable.merge([_enter, Fonts.changed]), _enter)),
        Padding(
          padding: EdgeInsets.fromLTRB(size.width * .08, size.height * _LogoPainter.at + em * 1.5, size.width * .08, size.height * .055 + 3 * _ScenePainter.block(size.width) + em * .4),
          child: Column(children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: _come(
                    .3,
                    Column(children: [
                      Text('WELCOME!', style: TextStyle(fontFamily: Fonts.title, fontSize: text * 1.45, height: 1.1, color: Logo.color)),
                      SizedBox(height: text * .9),
                      Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'Tap Continue to start playing. This means you accept our '),
                          TextSpan(text: 'Terms', style: link, recognizer: _terms),
                          const TextSpan(text: ' and '),
                          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
                          const TextSpan(text: '.'),
                        ]),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: Fonts.family(FontWeight.w700), fontWeight: FontWeight.w700, fontSize: text, height: 1.42, color: Logo.color),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            _come(
              .45,
              SizedBox(
                width: min(size.width * .58, 360),
                child: PressButton(
                  onTap: _go,
                  color: const Color(0xFF2DB24A),
                  radius: em * .4,
                  padding: EdgeInsets.symmetric(vertical: em * .36),
                  shadow: [BoxShadow(color: const Color(0xFF1F8F38), offset: Offset(0, em * .09))],
                  child: Text('CONTINUE', textAlign: TextAlign.center, style: TextStyle(fontFamily: Fonts.title, fontSize: em * .52, height: 1.1, letterSpacing: .6, color: Colors.white)),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// The logo glides up from its place on the first screen.
class _LogoPainter extends CustomPainter {
  _LogoPainter(Listenable repaint, this.enter) : super(repaint: repaint);
  final Animation<double> enter;
  static const at = .15;

  @override
  void paint(Canvas c, Size size) {
    final t = easeInOut((enter.value - .12) / .55);
    c.translate(size.width / 2, size.height * (Logo.splashAt + (at - Logo.splashAt) * t));
    Logo.paint(c, Logo.unit(size.width));
  }

  @override
  bool shouldRepaint(_LogoPainter old) => true;
}

/// A town built of game blocks at the bottom.
class _ScenePainter extends CustomPainter {
  const _ScenePainter();

  /// Blocks standing on each other, from left to right.
  static const _far = [3, 2, 2, 1, 2, 1, 1, 2, 2, 3, 3, 2, 1, 2, 2, 3], _near = [2, 1, 0, 0, 1, 1, 0, 0, 1, 1, 2, 1, 0, 0, 1, 2];

  /// The size of one block on a screen as wide as [w].
  static double block(double w) => w / (w > 600 ? _far.length : 11);

  @override
  void paint(Canvas c, Size size) {
    final ground = size.height * .945, step = block(size.width), n = (size.width / step).round();
    void town(List<int> high, Color color) {
      final paint = fill(color);
      for (var i = 0; i < n; i++) {
        for (var k = 0; k < high[i]; k++) {
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i * step, ground - (k + 1) * step, step, step).deflate(step * .045), Radius.circular(step * .2)), paint);
        }
      }
    }

    town(_far, const Color(0xFFF3F5FA));
    town(_near, const Color(0xFFE6EAF3));
    c.drawRect(Rect.fromLTRB(0, ground, size.width, size.height), fill(const Color(0xFFDCE1EC)));
  }

  @override
  bool shouldRepaint(_ScenePainter old) => false;
}
