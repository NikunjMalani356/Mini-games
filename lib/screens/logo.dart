import 'dart:math';
import 'package:flutter/material.dart';
import '../core/draw.dart';
import '../core/fonts.dart';

/// The name of the app, a colored strip and a short line below.
class Logo {
  static const name = 'PlayNook', line = 'Addictive games';
  static const color = Color(0xFF414954);

  /// The unit of size on a screen as wide as [w].
  static double unit(double w) => min(w * .126, 76.0);

  /// Where the middle of the name stands on the first screen, as a part of the
  /// height. The welcome screen takes it over from there.
  static const splashAt = .27;

  /// Draws it with the middle of the name at the origin.
  static void paint(Canvas c, double em) {
    final wide = _words(c, name, em * 1.21, em * .02, 0);
    _strip(c, Rect.fromCenter(center: Offset(0, em * .6), width: wide, height: em * .225));
    _words(c, line, em * .37, em * .01, em * .985);
  }

  /// Capitals in the font of the logo.
  static TextPainter text(String s, double size, double space, [Color color = Logo.color]) => TextPainter(
        text: TextSpan(text: s.toUpperCase(), style: TextStyle(fontFamily: Fonts.title, fontSize: size, height: 1, letterSpacing: space, color: color)),
        textDirection: TextDirection.ltr,
      )..layout();

  /// Writes [s] in the middle, at the height [y]. Returns the width.
  static double _words(Canvas c, String s, double size, double space, double y) {
    final t = text(s, size, space), w = t.width - space;
    t.paint(c, Offset(-w / 2, y - t.height / 2));
    return w;
  }

  /// A line of colored pieces, as wide as the name.
  static void _strip(Canvas c, Rect r) {
    const parts = [(.30, Color(0xFF1E9BFF)), (.10, Color(0xFFFFB800)), (.22, Color(0xFFFF4D6D)), (.10, Color(0xFF2ED158)), (.28, Color(0xFF7C4DFF))];
    final gap = r.height * .55, room = r.width - gap * (parts.length - 1);
    var x = r.left;
    for (final (part, color) in parts) {
      c.drawRRect(RRect.fromLTRBR(x, r.top, x + room * part, r.bottom, Radius.circular(r.height)), fill(color));
      x += room * part + gap;
    }
  }
}
