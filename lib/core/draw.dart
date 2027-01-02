import 'dart:math';
import 'package:flutter/material.dart';
import 'fonts.dart';

/// App palette.
class Pal {
  static const ink = Color(0xFF232855);
  static const page = Color(0xFFFEF3E1);

  // Screens, cards and buttons.
  static const slate = Color(0xFF424953);
  static const night = Color(0xFF2F333C);
  static const rose = Color(0xFFCC89AC);
  static const plum = Color(0xFF915998);
  static const amber = Color(0xFFFFBE30);
  static const cream = Color(0xFFFFE0B2);
  static const line = Color(0xFFD8A183);
  static const ice = Color(0xFFB8DDEF);
  static const aqua = Color(0xFF36E0BB);
  static const go = Color(0xFF44AB58);
  static const blue = Color(0xFF267EC5);
  static const red2 = Color(0xFFFE5D55);
  static const primary = Color(0xFF5B5BF0);
  static const coral = Color(0xFFFF6B6B);
  static const orange = Color(0xFFFF9447);
  static const sun = Color(0xFFFFC53D);
  static const mint = Color(0xFF27C39F);
  static const green = Color(0xFF6CCB4E);
  static const sky = Color(0xFF3DA9FC);
  static const violet = Color(0xFF9B6BFF);
  static const pink = Color(0xFFFF7AB6);
  static const teal = Color(0xFF22B8CF);
  static const brown = Color(0xFFA9714B);
  static const red = Color(0xFFE63E54);

  /// Distinct colors for pieces, in the order they get introduced.
  static const pieces = [coral, sky, sun, green, violet, orange, pink, teal, brown, Color(0xFF5C6B8A)];
}

/// While true, helpers draw plain flat shapes: no bevel, shine or shadow.
/// Used for the pictures on the menu cards.
bool flatArt = false;

/// While true, [text] uses the thickest weight. On for the menu pictures.
bool boldArt = false;

Color shade(Color c, double amt) =>
    amt >= 0 ? Color.lerp(c, Colors.white, amt)! : Color.lerp(c, const Color(0xFF10122E), -amt)!;

Color alpha(Color c, double a) => c.withValues(alpha: a.clamp(0.0, 1.0));

Paint fill(Color c) => Paint()..color = c;
Paint stroke(Color c, double w, {StrokeCap cap = StrokeCap.round}) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = cap
  ..strokeJoin = StrokeJoin.round;

final _textCache = <String, TextPainter>{};

/// For hot reload: lay all texts out again.
void clearTextCache() => _textCache.clear();

TextPainter _layout(String s, double size, Color color, bool bold, double? maxWidth, [TextAlign align = TextAlign.center]) {
  final sz = (size * 4).round() / 4;
  final weight = !bold ? FontWeight.w500 : (boldArt ? FontWeight.w900 : FontWeight.w700);
  final key = '$s|$sz|${color.toARGB32()}|${weight.value}|${maxWidth?.round()}|${align.index}';
  final hit = _textCache.remove(key);
  if (hit != null) return _textCache[key] = hit;
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: Fonts.family(weight),
        fontSize: sz,
        height: 1.1,
        color: color,
        fontWeight: weight,
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth ?? double.infinity);
  if (_textCache.length > 500) _textCache.remove(_textCache.keys.first)?.dispose();
  return _textCache[key] = tp;
}

/// Draws [s] centred on [at].
void text(Canvas c, String s, Offset at, double size, Color color,
    {bool bold = true, double? maxWidth, double scale = 1}) {
  if (size < 1 || scale <= 0) return;
  final tp = _layout(s, size, color, bold, maxWidth);
  if (scale != 1) {
    c.save();
    c.translate(at.dx, at.dy);
    c.scale(scale);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2 + size * .025));
    c.restore();
  } else {
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2 - size * .025));
  }
}

/// Draws [s] starting at the left middle point [at], wrapped to [maxWidth].
void textLeft(Canvas c, String s, Offset at, double size, Color color, {double? maxWidth}) {
  final tp = _layout(s, size, color, true, maxWidth, TextAlign.left);
  tp.paint(c, at - Offset(0, tp.height / 2));
}

double textWidth(String s, double size, {bool bold = true}) => _layout(s, size, Colors.white, bold, null).width;

final _icons = <(int, int), TextPainter>{};

/// A Material icon in the middle of [at].
void iconAt(Canvas c, IconData icon, Offset at, double size, Color color) {
  if (size <= 0) return;
  if (_icons.length > 300) _icons.clear();
  // Drawn at one size and scaled, so that growing icons do not fill the cache.
  final t = _icons[(icon.codePoint, color.toARGB32())] ??= TextPainter(
    text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 48, height: 1, color: color)),
    textDirection: TextDirection.ltr,
  )..layout();
  c.save();
  c.translate(at.dx, at.dy);
  c.scale(size / 48);
  t.paint(c, Offset(-t.width / 2, -t.height / 2));
  c.restore();
}

void rr(Canvas c, Rect r, double rad, Color color) =>
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(rad)), fill(color));

void rrStroke(Canvas c, Rect r, double rad, Color color, double w) =>
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(rad)), stroke(color, w));

/// Runs [body] with the canvas scaled (and optionally turned) around [at].
void at(Canvas c, Offset at, double scale, VoidCallback body, {double angle = 0, double? scaleY}) {
  if (scale == 0) return;
  c.save();
  c.translate(at.dx, at.dy);
  if (angle != 0) c.rotate(angle);
  if (scale != 1 || scaleY != null) c.scale(scale, scaleY ?? scale);
  body();
  c.restore();
}

/// A chunky toy-like tile: darker base, lit face and a soft top shine.
void tile(Canvas c, Rect r, double rad, Color color, {double depth = .09, bool shine = true}) {
  if (flatArt) return rr(c, r, rad, color);
  final d = r.height * depth;
  rr(c, r, rad, shade(color, -.28));
  final face = Rect.fromLTRB(r.left, r.top, r.right, r.bottom - d);
  c.drawRRect(
    RRect.fromRectAndRadius(face, Radius.circular(rad)),
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [shade(color, .16), color],
      ).createShader(face),
  );
  if (shine) {
    rr(c, Rect.fromLTWH(face.left + face.width * .12, face.top + face.height * .08, face.width * .76, face.height * .14),
        rad, alpha(Colors.white, .28));
  }
}

/// A square block with four slanted edges around a flat face: the light comes
/// from the top left. Blocks that touch are parted by a thin dark seam.
void block(Canvas c, Rect r, Color color, {double gap = .04}) {
  if (flatArt) {
    final b = r.deflate(r.width * gap);
    return rr(c, b, b.width * .16, color);
  }
  final b = r.deflate(r.width * .014), face = b.deflate(b.width * .14), round = b.width * .045;
  c.drawRect(r.inflate(r.width * .012), fill(Color.lerp(color, Colors.black, .67)!));
  c.save();
  c.clipRRect(RRect.fromRectAndRadius(b, Radius.circular(round)));
  c.drawRect(b, fill(Color.lerp(color, Colors.white, .19)!)); // Left edge.
  c.drawPath(polygon([b.topLeft, b.topRight, face.topRight, face.topLeft]), fill(Color.lerp(color, Colors.white, .4)!));
  c.drawPath(polygon([b.topRight, b.bottomRight, face.bottomRight, face.topRight]), fill(Color.lerp(color, Colors.black, .16)!));
  c.drawPath(polygon([b.bottomLeft, b.bottomRight, face.bottomRight, face.bottomLeft]), fill(Color.lerp(color, Colors.black, .23)!));
  c.restore();
  rr(c, face, round, color);
  c.drawPath(polygon([face.topRight.translate(0, round), face.bottomRight.translate(0, -round), face.bottomRight.translate(-round, 0), face.bottomLeft.translate(round, 0)]),
      fill(alpha(Colors.black, .022)));
}

/// Glossy ball.
void ball(Canvas c, Offset p, double r, Color color, {bool shadow = true}) {
  if (flatArt) return c.drawCircle(p, r, fill(color));
  if (shadow) c.drawCircle(p + Offset(r * .22, r * .3), r, fill(alpha(Colors.black, .22)));
  c.drawCircle(
    p,
    r,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.4, -.45),
        radius: 1.1,
        colors: [shade(color, .55), color, shade(color, -.35)],
        stops: const [0, .45, 1],
      ).createShader(Rect.fromCircle(center: p, radius: r)),
  );
  c.drawCircle(p + Offset(-r * .36, -r * .42), r * .2, fill(alpha(Colors.white, .75)));
}

Path starPath(Offset p, double r, {int n = 5, double inner = .48, double rot = -pi / 2}) {
  final path = Path();
  for (var i = 0; i < n * 2; i++) {
    final a = rot + i * pi / n;
    final q = p + Offset.fromDirection(a, i.isEven ? r : r * inner);
    i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
  }
  return path..close();
}

Path heartPath(Offset p, double r) => Path()
  ..moveTo(p.dx, p.dy + r * .9)
  ..cubicTo(p.dx - r * 1.5, p.dy - r * .1, p.dx - r * .85, p.dy - r * 1.2, p.dx, p.dy - r * .4)
  ..cubicTo(p.dx + r * .85, p.dy - r * 1.2, p.dx + r * 1.5, p.dy - r * .1, p.dx, p.dy + r * .9)
  ..close();

Path polygon(List<Offset> pts) => Path()..addPolygon(pts, true);

void cross(Canvas c, Offset p, double r, Color color, [double? w]) {
  final s = stroke(color, w ?? r * .42);
  c.drawLine(p + Offset(-r, -r), p + Offset(r, r), s);
  c.drawLine(p + Offset(r, -r), p + Offset(-r, r), s);
}

double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
double easeOut(double t) => 1 - pow(1 - clamp01(t), 3).toDouble();
double easeInOut(double t) {
  t = clamp01(t);
  return t < .5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2;
}

double backOut(double t) {
  t = clamp01(t) - 1;
  return 1 + 2.4 * t * t * t + 1.4 * t * t;
}

/// Frame-rate independent smoothing of [v] towards [target].
double approach(double v, double target, double dt, [double speed = 12]) {
  final n = target + (v - target) * exp(-speed * dt);
  return (n - target).abs() < .001 ? target : n;
}

Offset approachO(Offset v, Offset target, double dt, [double speed = 14]) =>
    Offset(approach(v.dx, target.dx, dt, speed), approach(v.dy, target.dy, dt, speed));
