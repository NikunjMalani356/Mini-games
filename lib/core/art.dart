import 'dart:math';
import 'package:flutter/material.dart';
import 'draw.dart';

/// All pictures in the app are drawn in code, so they stay sharp on every
/// screen and belong to this project.

const petColors = [
  Color(0xFFF2A65A), Color(0xFFC08457), Color(0xFFF7A8B8), Color(0xFFF5F5F5), Color(0xFFEE7B3A), //
  Color(0xFF9A6B4B), Color(0xFF7CC25B), Color(0xFFE9E2F4), Color(0xFFA5AEBD), Color(0xFFFFD84D),
];

/// Animal head [kind] 0..9: cat, dog, pig, panda, fox, bear, frog, bunny, koala, chick.
void pet(Canvas c, Offset p, double r, int kind, {bool sad = false}) {
  kind %= 10;
  final base = petColors[kind], dark = shade(base, -.3);
  const ink = Color(0xFF2B2340);
  Offset o(double x, double y) => p + Offset(x * r, y * r);
  void circ(double x, double y, double k, Color col) => c.drawCircle(o(x, y), r * k, fill(col));
  void ov(double x, double y, double w, double h, Color col) =>
      c.drawOval(Rect.fromCenter(center: o(x, y), width: w * r, height: h * r), fill(col));

  switch (kind) {
    case 0 || 4: // pointed ears
      for (final s in [-1.0, 1.0]) {
        c.drawPath(polygon([o(s * .92, -.98), o(s * .95, -.1), o(s * .2, -.62)]), fill(base));
        c.drawPath(polygon([o(s * .8, -.74), o(s * .8, -.25), o(s * .38, -.55)]),
            fill(kind == 0 ? const Color(0xFFFFC7C7) : const Color(0xFF5A3A2E)));
      }
    case 1: // floppy ears
      for (final s in [-1.0, 1.0]) {
        c.save();
        c.translate(o(s * .84, -.1).dx, o(s * .84, -.1).dy);
        c.rotate(-s * .25);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: r * .55, height: r * 1.25), fill(dark));
        c.restore();
      }
    case 2:
      for (final s in [-1.0, 1.0]) c.drawPath(polygon([o(s * .82, -.95), o(s * .85, -.3), o(s * .25, -.7)]), fill(dark));
    case 3 || 5 || 8:
      final k = kind == 8 ? .46 : .32;
      for (final s in [-1.0, 1.0]) {
        circ(s * (kind == 8 ? .82 : .66), kind == 8 ? -.45 : -.68, k, kind == 3 ? ink : (kind == 8 ? base : dark));
        circ(s * (kind == 8 ? .82 : .66), kind == 8 ? -.45 : -.68, k * .55, kind == 3 ? ink : const Color(0xFFFFCBD3));
      }
    case 6:
      for (final s in [-1.0, 1.0]) circ(s * .5, -.68, .34, base);
    case 7:
      for (final s in [-1.0, 1.0]) {
        ov(s * .36, -.95, .42, 1.1, base);
        ov(s * .36, -.92, .2, .8, const Color(0xFFFFB3C7));
      }
    default:
      c.drawPath(polygon([o(-.12, -.8), o(-.2, -1.15), o(.03, -.98), o(.18, -1.18), o(.14, -.8)]), fill(Pal.orange));
  }
  ov(0, .06, 1.86, 1.7, base);
  // Face markings.
  if (kind == 4) {
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCenter(center: o(0, .06), width: 1.86 * r, height: 1.7 * r)));
    c.drawPath(polygon([o(-1, .1), o(-.05, .35), o(0, 1), o(-1, 1)]), fill(Colors.white));
    c.drawPath(polygon([o(1, .1), o(.05, .35), o(0, 1), o(1, 1)]), fill(Colors.white));
    c.restore();
  }
  if (kind == 3) {
    for (final s in [-1.0, 1.0]) ov(s * .38, -.02, .5, .56, ink);
  }
  if (kind == 1) ov(0, .42, .95, .66, const Color(0xFFF5E3CF));
  if (kind == 5) ov(0, .42, .85, .6, const Color(0xFFE2C3A5));
  if (kind == 0) {
    for (final x in [-.18, 0.0, .18]) c.drawLine(o(x, -.74), o(x * .8, -.45), stroke(dark, r * .08));
  }
  // Eyes.
  final ey = kind == 6 ? -.68 : -.02, ex = kind == 6 ? .5 : .38;
  for (final s in [-1.0, 1.0]) {
    if (kind == 3 || kind == 6) circ(s * ex, ey, .17, Colors.white);
    circ(s * ex, ey, kind == 3 || kind == 6 ? .1 : .13, ink);
    circ(s * ex - .04, ey - .05, .045, Colors.white);
    circ(s * .62, .36, .12, alpha(const Color(0xFFFF6F91), .38));
  }
  // Nose and mouth.
  if (kind == 2) {
    ov(0, .3, .62, .42, dark);
    for (final s in [-1.0, 1.0]) ov(s * .13, .3, .1, .17, ink);
  } else if (kind == 9) {
    c.drawPath(polygon([o(-.2, .22), o(.2, .22), o(0, .5)]), fill(Pal.orange));
  } else if (kind == 8) {
    ov(0, .22, .3, .46, ink);
  } else if (kind != 6) {
    ov(0, .24, .26, .18, kind == 0 || kind == 7 ? const Color(0xFFFF7E9B) : ink);
  }
  if (kind != 9) {
    final m = kind == 6 ? .25 : .5;
    final path = Path();
    if (sad) {
      path.moveTo(o(-.22, m + .18).dx, o(0, m + .18).dy);
      path.quadraticBezierTo(o(0, 0).dx, o(0, m - .06).dy, o(.22, 0).dx, o(0, m + .18).dy);
    } else {
      final w = kind == 6 ? .45 : .22;
      path.moveTo(o(-w, 0).dx, o(0, m).dy);
      path.quadraticBezierTo(o(0, 0).dx, o(0, m + .26).dy, o(w, 0).dx, o(0, m).dy);
    }
    c.drawPath(path, stroke(ink, r * .075));
  }
}

const fruitColors = [
  Color(0xFF5B6EE1), Color(0xFFE8344E), Color(0xFF9B59D0), Color(0xFFFF9F2E), Color(0xFFE5533D), Color(0xFFB7D545), //
  Color(0xFFFFB199), Color(0xFFFFD23F), Color(0xFF8BC34A), Color(0xFF43A047), Color(0xFFFFD84D), Color(0xFFFF7A30),
  Color(0xFF8E4EC6), Color(0xFFA5713F), Color(0xFFF06292), Color(0xFF4DB6AC),
];

/// The same foods in full, bright colors.
const vividFruitColors = [
  Color(0xFF2B62FF), Color(0xFFF00B38), Color(0xFFB423F0), Color(0xFFFF8A00), Color(0xFFFF2A1B), Color(0xFF9BE000), //
  Color(0xFFFF8570), Color(0xFFFFE000), Color(0xFF7ED600), Color(0xFF14BF3E), Color(0xFFFFCC00), Color(0xFFFF6500),
  Color(0xFF6E1CE0), Color(0xFFE07A1A), Color(0xFFFF2478), Color(0xFF00C8C0),
];

const fruitCount = 16;

/// Food [kind]: 0 blueberry, 1 cherry, 2 plum, 3 orange, 4 apple, 5 pear, 6 peach,
/// 7 lemon, 8 kiwi, 9 melon, 10 banana, 11 carrot, 12 aubergine, 13 acorn, 14 strawberry, 15 mushroom.
void fruit(Canvas c, Offset p, double r, int kind, {bool face = false, bool vivid = false}) {
  kind %= fruitCount;
  final base = (vivid ? vividFruitColors : fruitColors)[kind];
  final leaf = Color(vivid ? 0xFF12B83A : 0xFF3FA34D), stem = Color(vivid ? 0xFF8A4A14 : 0xFF6B4A2B);
  // Shading that keeps the color full: deeper instead of greyer.
  Color deep() {
    final h = HSLColor.fromColor(base);
    return h.withSaturation(1).withLightness(h.lightness * .74).toColor();
  }

  Offset o(double x, double y) => p + Offset(x * r, y * r);
  Rect oval(double x, double y, double w, double h) => Rect.fromCenter(center: o(x, y), width: w * r, height: h * r);
  void ov(double x, double y, double w, double h, Color col) => c.drawOval(oval(x, y, w, h), fill(col));
  void body(Path path) => c.drawPath(
      path,
      flatArt ? fill(base) : (Paint()
        ..shader = RadialGradient(
            center: const Alignment(-.35, -.4),
            radius: 1.15,
            colors: vivid ? [shade(base, .3), base, deep()] : [shade(base, .38), base, shade(base, -.2)],
            stops: vivid ? const [0, .38, 1] : const [0, .5, 1]).createShader(Rect.fromCircle(center: p, radius: r))));
  void round([double k = 1, double y = 0]) => body(Path()..addOval(oval(0, y, 2 * k, 2 * k)));
  void leafAt(double x, double y, double a, [double k = .5]) {
    c.save();
    c.translate(o(x, y).dx, o(x, y).dy);
    c.rotate(a);
    c.drawPath(
        Path()
          ..quadraticBezierTo(r * k * .5, -r * k * .55, r * k, 0)
          ..quadraticBezierTo(r * k * .5, r * k * .4, 0, 0),
        fill(leaf));
    c.restore();
  }

  void shine([double x = -.42, double y = -.45]) {
    if (!flatArt) ov(x, y, .34, .22, alpha(Colors.white, .5));
  }

  switch (kind) {
    case 0:
      round();
      c.drawPath(starPath(o(0, -.6), r * .34, inner: .55), fill(shade(base, -.4)));
      shine(-.5, -.3);
    case 1:
      c.drawPath(
          Path()
            ..moveTo(o(-.42, .2).dx, o(0, .2).dy)
            ..quadraticBezierTo(o(-.2, 0).dx, o(0, -.6).dy, o(.25, 0).dx, o(0, -.95).dy)
            ..quadraticBezierTo(o(.45, 0).dx, o(0, -.4).dy, o(.48, 0).dx, o(0, .1).dy),
          stroke(leaf, r * .1));
      leafAt(.25, -.9, -.1, .65);
      body(Path()
        ..addOval(oval(-.42, .42, 1.06, 1.06))
        ..addOval(oval(.5, .34, 1, 1)));
      ov(-.62, .22, .24, .17, alpha(Colors.white, .6));
      ov(.32, .14, .24, .17, alpha(Colors.white, .6));
    case 2:
      round(.96, .04);
      c.drawArc(oval(.5, 0, 1.4, 2.2), pi * .72, pi * .56, false, stroke(shade(base, -.22), r * .07));
      c.drawLine(o(0, -.85), o(.1, -1.1), stroke(stem, r * .11));
      leafAt(.1, -1, -.3);
      shine();
    case 3:
      round();
      for (final q in [(-.3, .5), (.3, .35), (.05, .7), (.55, 0.0), (-.55, .1)]) {
        c.drawCircle(o(q.$1, q.$2), r * .045, fill(shade(base, -.22)));
      }
      leafAt(0, -.88, -.45, .6);
      c.drawCircle(o(0, -.86), r * .09, fill(stem));
      shine();
    case 4:
      body(Path()
        ..moveTo(o(0, -.62).dx, o(0, -.62).dy)
        ..cubicTo(o(.5, 0).dx, o(0, -1.05).dy, o(1.12, 0).dx, o(0, -.65).dy, o(.96, 0).dx, o(0, .1).dy)
        ..cubicTo(o(.82, 0).dx, o(0, .95).dy, o(.35, 0).dx, o(0, 1.08).dy, o(0, 0).dx, o(0, .9).dy)
        ..cubicTo(o(-.35, 0).dx, o(0, 1.08).dy, o(-.82, 0).dx, o(0, .95).dy, o(-.96, 0).dx, o(0, .1).dy)
        ..cubicTo(o(-1.12, 0).dx, o(0, -.65).dy, o(-.5, 0).dx, o(0, -1.05).dy, o(0, 0).dx, o(0, -.62).dy));
      c.drawLine(o(0, -.6), o(.08, -1.02), stroke(stem, r * .12));
      leafAt(.08, -.86, -.35, .55);
      shine(-.5, -.35);
    case 5:
      body(Path()
        ..moveTo(o(0, 0).dx, o(0, -.92).dy)
        ..cubicTo(o(.55, 0).dx, o(0, -.92).dy, o(.4, 0).dx, o(0, -.3).dy, o(.7, 0).dx, o(0, .1).dy)
        ..cubicTo(o(1.1, 0).dx, o(0, .75).dy, o(.5, 0).dx, o(0, 1.02).dy, o(0, 0).dx, o(0, 1).dy)
        ..cubicTo(o(-.5, 0).dx, o(0, 1.02).dy, o(-1.1, 0).dx, o(0, .75).dy, o(-.7, 0).dx, o(0, .1).dy)
        ..cubicTo(o(-.4, 0).dx, o(0, -.3).dy, o(-.55, 0).dx, o(0, -.92).dy, o(0, 0).dx, o(0, -.92).dy));
      c.drawLine(o(0, -.85), o(.1, -1.15), stroke(stem, r * .11));
      leafAt(.06, -1, -.1);
      shine(-.35, .2);
    case 6:
      round(.98, .02);
      c.drawArc(oval(-.55, 0, 1.5, 2.1), -pi * .3, pi * .6, false, stroke(alpha(Pal.coral, .55), r * .08));
      leafAt(0, -.9, -.4, .62);
      leafAt(0, -.9, -2.6, .5);
      shine(-.5, -.35);
    case 7:
      body(Path()
        ..moveTo(o(-1.05, 0).dx, o(0, 0).dy)
        ..cubicTo(o(-.8, 0).dx, o(0, -.2).dy, o(-.75, 0).dx, o(0, -.82).dy, o(0, 0).dx, o(0, -.82).dy)
        ..cubicTo(o(.75, 0).dx, o(0, -.82).dy, o(.8, 0).dx, o(0, -.2).dy, o(1.05, 0).dx, o(0, 0).dy)
        ..cubicTo(o(.8, 0).dx, o(0, .2).dy, o(.75, 0).dx, o(0, .82).dy, o(0, 0).dx, o(0, .82).dy)
        ..cubicTo(o(-.75, 0).dx, o(0, .82).dy, o(-.8, 0).dx, o(0, .2).dy, o(-1.05, 0).dx, o(0, 0).dy));
      shine(-.35, -.4);
    case 8:
      c.drawCircle(p, r, fill(Color(vivid ? 0xFFA85A14 : 0xFF8D6239)));
      c.drawCircle(p, r * .86, fill(Color(vivid ? 0xFF8FE600 : 0xFFA6D65C)));
      ov(0, 0, .55, .5, const Color(0xFFF2F8D8));
      for (var i = 0; i < 12; i++) {
        final a = i * pi / 6;
        c.save();
        c.translate(p.dx + cos(a) * r * .5, p.dy + sin(a) * r * .5);
        c.rotate(a);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: r * .2, height: r * .1), fill(const Color(0xFF2E2A1F)));
        c.restore();
      }
    case 9:
      round();
      c.save();
      c.clipPath(Path()..addOval(oval(0, 0, 2, 2)));
      for (final x in [-.72, -.28, .28, .72]) {
        final z = Path()..moveTo(o(x * .35, -1).dx, o(0, -1).dy);
        for (var i = 1; i <= 10; i++) {
          final y = -1 + i * .2, w = sqrt(max(0, 1 - y * y));
          z.lineTo(o(x * (.35 + w * .75) + (i.isEven ? .05 : -.05), 0).dx, o(0, y).dy);
        }
        c.drawPath(z, stroke(Color(vivid ? 0xFF067A24 : 0xFF1F6B2B), r * .13));
      }
      c.restore();
      shine();
    case 10:
      body(Path()
        ..moveTo(o(-.85, 0).dx, o(0, -.62).dy)
        ..cubicTo(o(-.75, 0).dx, o(0, .75).dy, o(.35, 0).dx, o(0, 1.05).dy, o(1, 0).dx, o(0, .3).dy)
        ..cubicTo(o(.35, 0).dx, o(0, .5).dy, o(-.2, 0).dx, o(0, .2).dy, o(-.52, 0).dx, o(0, -.72).dy)
        ..close());
      c.drawLine(o(-.68, -.66), o(-.66, -.95), stroke(stem, r * .2));
      c.drawCircle(o(.98, .31), r * .09, fill(stem));
    case 11:
      for (final a in [-2.1, -1.57, -1.05]) {
        c.drawLine(o(-.1, -.4), o(-.1 + cos(a) * .75, -.4 + sin(a) * .7), stroke(leaf, r * .2));
      }
      body(Path()
        ..moveTo(o(-.55, 0).dx, o(0, -.4).dy)
        ..quadraticBezierTo(o(-.1, 0).dx, o(0, -.7).dy, o(.42, 0).dx, o(0, -.4).dy)
        ..quadraticBezierTo(o(.4, 0).dx, o(0, .5).dy, o(-.02, 0).dx, o(0, 1.05).dy)
        ..quadraticBezierTo(o(-.45, 0).dx, o(0, .5).dy, o(-.55, 0).dx, o(0, -.4).dy));
      for (final y in [-.1, .2, .5]) c.drawLine(o(-.38 + y * .3, y), o(-.1 + y * .1, y + .03), stroke(shade(base, -.25), r * .07));
    case 12:
      body(Path()
        ..moveTo(o(.45, 0).dx, o(0, -.72).dy)
        ..cubicTo(o(1.05, 0).dx, o(0, -.2).dy, o(.75, 0).dx, o(0, 1.05).dy, o(-.2, 0).dx, o(0, .98).dy)
        ..cubicTo(o(-1.1, 0).dx, o(0, .9).dy, o(-1, 0).dx, o(0, .1).dy, o(-.35, 0).dx, o(0, -.1).dy)
        ..cubicTo(o(0, 0).dx, o(0, -.25).dy, o(0, 0).dx, o(0, -.6).dy, o(.45, 0).dx, o(0, -.72).dy));
      c.drawLine(o(.42, -.6), o(.65, -1), stroke(leaf, r * .2));
      for (final a in [.4, 1.7, 2.8]) leafAt(.4, -.62, a, .5);
      shine(-.4, .3);
    case 13:
      body(Path()
        ..moveTo(o(-.66, 0).dx, o(0, -.2).dy)
        ..cubicTo(o(-.66, 0).dx, o(0, .6).dy, o(-.2, 0).dx, o(0, .85).dy, o(0, 0).dx, o(0, 1.05).dy)
        ..cubicTo(o(.2, 0).dx, o(0, .85).dy, o(.66, 0).dx, o(0, .6).dy, o(.66, 0).dx, o(0, -.2).dy));
      c.drawPath(
          Path()
            ..moveTo(o(-.88, 0).dx, o(0, -.12).dy)
            ..cubicTo(o(-.85, 0).dx, o(0, -1).dy, o(.85, 0).dx, o(0, -1).dy, o(.88, 0).dx, o(0, -.12).dy)
            ..close(),
          fill(stem));
      c.drawLine(o(0, -.7), o(.08, -1.05), stroke(stem, r * .15));
      shine(-.25, .2);
    case 14:
      body(Path()
        ..moveTo(o(0, 0).dx, o(0, -.6).dy)
        ..cubicTo(o(.7, 0).dx, o(0, -.95).dy, o(1.1, 0).dx, o(0, -.3).dy, o(.8, 0).dx, o(0, .25).dy)
        ..cubicTo(o(.6, 0).dx, o(0, .7).dy, o(.25, 0).dx, o(0, 1.02).dy, o(0, 0).dx, o(0, 1.02).dy)
        ..cubicTo(o(-.25, 0).dx, o(0, 1.02).dy, o(-.6, 0).dx, o(0, .7).dy, o(-.8, 0).dx, o(0, .25).dy)
        ..cubicTo(o(-1.1, 0).dx, o(0, -.3).dy, o(-.7, 0).dx, o(0, -.95).dy, o(0, 0).dx, o(0, -.6).dy));
      for (final q in [(-.45, -.1), (.0, -.05), (.45, -.1), (-.22, .32), (.22, .32), (0.0, .68)]) {
        c.drawOval(oval(q.$1, q.$2, .1, .16), fill(const Color(0xFFFFF0B3)));
      }
      c.drawPath(starPath(o(0, -.62), r * .55, inner: .4), fill(leaf));
    default:
      c.drawRRect(RRect.fromRectAndRadius(oval(0, .5, .72, 1), Radius.circular(r * .3)), fill(Color(vivid ? 0xFFFFDFA6 : 0xFFFFF1DC)));
      body(Path()
        ..moveTo(o(-1, 0).dx, o(0, .2).dy)
        ..cubicTo(o(-1, 0).dx, o(0, -1.25).dy, o(1, 0).dx, o(0, -1.25).dy, o(1, 0).dx, o(0, .2).dy)
        ..close());
      ov(-.42, -.3, .36, .32, Colors.white);
      ov(.35, -.45, .42, .36, Colors.white);
      ov(.05, -.02, .26, .2, Colors.white);
  }
  if (face) {
    const ink = Color(0xFF33241F);
    for (final s in [-1.0, 1.0]) {
      c.drawCircle(o(s * .3, .08), r * .09, fill(ink));
      c.drawCircle(o(s * .3 - .03, .045), r * .032, fill(Colors.white));
      ov(s * .5, .28, .2, .12, alpha(const Color(0xFFFF4F79), .4));
    }
    c.drawArc(oval(0, .2, .32, .3), .25, pi - .5, false, stroke(ink, r * .07));
  }
}

/// Traits of one character in "Guess the Face".
class Face {
  const Face({required this.name, required this.hair, required this.long, required this.glasses, required this.hat, required this.beard, required this.earrings, required this.skin, required this.bow});
  final String name;
  final int hair; // 0 black, 1 brown, 2 blond, 3 red, 4 white
  final int skin;
  final bool long, glasses, hat, beard, earrings, bow;
}

const hairColors = [Color(0xFF2B2532), Color(0xFF7B4A2A), Color(0xFFF2C14E), Color(0xFFD9512C), Color(0xFFDADDE6)];
const skinColors = [Color(0xFFFFDFC4), Color(0xFFF0C19A), Color(0xFFC68642), Color(0xFF8D5524)];

void person(Canvas c, Offset p, double r, Face f, {Color shirt = Pal.sky}) {
  Offset o(double x, double y) => p + Offset(x * r, y * r);
  Rect oval(double x, double y, double w, double h) => Rect.fromCenter(center: o(x, y), width: w * r, height: h * r);
  final hair = hairColors[f.hair], skin = skinColors[f.skin];
  const ink = Color(0xFF2B2340);
  c.save();
  c.clipRect(oval(0, 0, 2.2, 2.2));
  if (f.long) {
    c.drawRRect(RRect.fromRectAndRadius(oval(0, .12, 1.46, 1.62), Radius.circular(r * .62)), fill(hair));
  }
  c.drawOval(oval(0, 1.16, 1.7, 1), fill(shirt));
  c.drawRect(oval(0, .66, .38, .4), fill(shade(skin, -.12)));
  c.drawOval(oval(0, .02, 1.12, 1.28), fill(skin));
  for (final s in [-1.0, 1.0]) {
    if (!f.long) c.drawCircle(o(s * .56, .06), r * .12, fill(shade(skin, -.06)));
  }
  if (f.beard) {
    c.drawPath(
        Path()
          ..moveTo(o(-.55, 0).dx, o(0, .1).dy)
          ..cubicTo(o(-.55, 0).dx, o(0, .95).dy, o(.55, 0).dx, o(0, .95).dy, o(.55, 0).dx, o(0, .1).dy)
          ..quadraticBezierTo(o(.3, 0).dx, o(0, .28).dy, o(0, 0).dx, o(0, .26).dy)
          ..quadraticBezierTo(o(-.3, 0).dx, o(0, .28).dy, o(-.55, 0).dx, o(0, .1).dy),
        fill(hair));
  }
  // Fringe.
  c.drawPath(
      Path()
        ..moveTo(o(-.62, 0).dx, o(0, .02).dy)
        ..cubicTo(o(-.72, 0).dx, o(0, -.95).dy, o(.72, 0).dx, o(0, -.95).dy, o(.62, 0).dx, o(0, .02).dy)
        ..cubicTo(o(.5, 0).dx, o(0, -.34).dy, o(.1, 0).dx, o(0, -.4).dy, o(-.1, 0).dx, o(0, -.42).dy)
        ..cubicTo(o(-.35, 0).dx, o(0, -.34).dy, o(-.52, 0).dx, o(0, -.24).dy, o(-.62, 0).dx, o(0, .02).dy),
      fill(hair));
  for (final s in [-1.0, 1.0]) {
    c.drawCircle(o(s * .23, .02), r * .068, fill(ink));
    c.drawLine(o(s * .33, -.16), o(s * .14, -.18), stroke(shade(hair, -.2), r * .05));
    if (f.earrings) {
      c.drawCircle(o(s * .57, .3), r * .085, fill(Pal.sun));
    }
    if (f.glasses) {
      c.drawCircle(o(s * .24, .03), r * .19, fill(alpha(Colors.white, .35)));
      c.drawCircle(o(s * .24, .03), r * .19, stroke(ink, r * .055));
    }
  }
  if (f.glasses) c.drawLine(o(-.06, .02), o(.06, .02), stroke(ink, r * .055));
  c.drawArc(oval(0, .3, .36, .26), .3, pi - .6, false, stroke(f.beard ? Colors.white : const Color(0xFFB5403C), r * .065));
  if (f.hat) {
    final hc = shade(shirt, -.2);
    c.drawPath(
        Path()
          ..moveTo(o(-.62, 0).dx, o(0, -.28).dy)
          ..cubicTo(o(-.62, 0).dx, o(0, -1.15).dy, o(.62, 0).dx, o(0, -1.15).dy, o(.62, 0).dx, o(0, -.28).dy)
          ..close(),
        fill(hc));
    c.drawRRect(RRect.fromRectAndRadius(oval(0, -.3, 1.56, .2), Radius.circular(r * .1)), fill(shade(hc, -.25)));
  }
  if (f.bow) {
    final b = o(.42, f.hat ? -.72 : -.58);
    c.drawPath(polygon([b, b + Offset(-r * .28, -r * .18), b + Offset(-r * .28, r * .18)]), fill(Pal.pink));
    c.drawPath(polygon([b, b + Offset(r * .28, -r * .18), b + Offset(r * .28, r * .18)]), fill(Pal.pink));
    c.drawCircle(b, r * .08, fill(Pal.red));
  }
  c.restore();
}
