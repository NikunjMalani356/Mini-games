import 'dart:math';
import 'package:flutter/material.dart';
import 'draw.dart';

/// The animals of Zoodoku: heads with paws that breathe, blink, look around
/// and hop. Everything is drawn in units of the head radius, so the gradients
/// can be kept between frames.
const zooCount = 12;

/// Main fur color per kind: 0 lion, 1 panda, 2 monkey, 3 fox, 4 rabbit, 5 koala,
/// 6 frog, 7 pig, 8 puppy, 9 kitten, 10 chick, 11 tiger.
const zooColors = [
  Color(0xFFF9CB62), Color(0xFFFBF8F4), Color(0xFF9C6540), Color(0xFFF2803A), Color(0xFFF1E9F7), Color(0xFFA9B4C6), //
  Color(0xFF76CB55), Color(0xFFFF9FB8), Color(0xFFF9E7CB), Color(0xFF8E9DBB), Color(0xFFFFDC55), Color(0xFFFFA53C),
];

const _ink = Color(0xFF2E2230), _white = Color(0xFFFFFFFF), _tongue = Color(0xFFFF7D8E);
final _paints = <int, Paint>{};

/// For hot reload: build the fur paints again.
void zooReload() => _paints.clear();

/// Fur lit from the upper left. The paint is built once per color.
Paint _fur(Color c, {double soft = 1}) => _paints[Object.hash(c.toARGB32(), soft)] ??= Paint()
  ..shader = RadialGradient(
    center: const Alignment(-.35, -.55),
    radius: 1.15,
    colors: [shade(c, .3 * soft), c, shade(c, -.2 * soft)],
    stops: const [0, .5, 1],
  ).createShader(const Rect.fromLTRB(-1, -.85, 1, .95));

/// What the face is doing right now.
class ZooPose {
  const ZooPose({this.joy = 0, this.blink = 0, this.ear = 0, this.look = Offset.zero, this.wave = 0, this.sad = false});

  /// 0 calm smile, 1 laughing with closed eyes.
  final double joy;

  /// 0 open eyes, 1 shut.
  final double blink;

  /// Ear swing in radians.
  final double ear;

  /// Where the pupils point, each axis -1 to 1.
  final Offset look;

  /// Paws up, 0 to 1.
  final double wave;
  final bool sad;
}

Rect _oval(double x, double y, double w, double h) => Rect.fromCenter(center: Offset(x, y), width: w, height: h);

/// One animal head at [p] with radius [r]. With [flat] it is only a silhouette.
void zooHead(Canvas c, Offset p, double r, int kind, {ZooPose pose = const ZooPose(), Color? flat}) {
  if (r <= 0) return;
  c.save();
  c.translate(p.dx, p.dy);
  c.scale(r);
  final base = zooColors[kind];
  final dark = shade(base, -.35);
  Paint paint(Color col, {double soft = 1}) => flat == null ? _fur(col, soft: soft) : fill(flat);
  Paint plain(Color col) => fill(flat ?? col);

  void ears(double x, double y, void Function(double s) draw, {double swing = 1}) {
    for (final s in [-1.0, 1.0]) {
      c.save();
      c.translate(s * x, y);
      c.rotate(s * pose.ear * swing);
      draw(s);
      c.restore();
    }
  }

  void roundEars(double x, double y, double k, Color out, Color inner) => ears(x, y, (s) {
        c.drawCircle(Offset(s * .06, -.1), k, paint(out));
        c.drawCircle(Offset(s * .05, -.07), k * .58, plain(inner));
      });

  void pointEars(Color out, Color inner, {Color? tip, double tall = 1}) => ears(.55, -.45, (s) {
        Path ear(double k, double drop) => Path()
          ..moveTo(-s * .36 * k, drop)
          ..quadraticBezierTo(s * .02, -.62 * tall * k, s * .3 * k, -.68 * tall * k + drop * .5)
          ..quadraticBezierTo(s * .5 * k, -.4 * k, s * .36 * k, .3 * k + drop)
          ..close();
        c.drawPath(ear(1, 0), paint(out));
        if (tip != null && flat == null) {
          c.save();
          c.clipRect(const Rect.fromLTRB(-1, -1, 1, -.36));
          c.drawPath(ear(1, 0), fill(tip));
          c.restore();
        }
        c.drawPath(ear(.62, -.02), plain(inner));
      });

  switch (kind) {
    case 0: // The mane goes first, behind everything.
      for (var ring = 0; ring < 2; ring++) {
        for (var i = 0; i < 14; i++) {
          final a = i * pi / 7 + ring * .22 + pose.ear * .25;
          c.drawCircle(Offset(cos(a) * (.86 - ring * .1), sin(a) * (.8 - ring * .1) + .04), .29 - ring * .02,
              plain(ring == 0 ? const Color(0xFFA8551F) : const Color(0xFFCB6D29)));
        }
      }
      roundEars(.62, -.62, .23, base, const Color(0xFFE9967A));
    case 1:
      roundEars(.62, -.62, .33, const Color(0xFF3B3546), const Color(0xFF5A5266));
    case 2:
      roundEars(.9, .08, .33, base, const Color(0xFFF3C6A0));
    case 3:
      pointEars(base, const Color(0xFFFFE3CC), tip: const Color(0xFF5A332B), tall: 1.12);
    case 4:
      ears(.34, -.62, (s) {
        c.save();
        c.rotate(s * .16);
        c.drawOval(_oval(0, -.38, .4, 1.06), paint(base));
        c.drawOval(_oval(0, -.36, .2, .76), plain(const Color(0xFFFFB6CB)));
        c.restore();
      });
    case 5:
      ears(.8, -.4, (s) {
        for (final o in const [Offset(0, 0), Offset(.16, .2), Offset(.2, -.12), Offset(0, -.24)]) {
          c.drawCircle(Offset(o.dx * s, o.dy), .28, paint(base));
        }
        c.drawCircle(Offset(s * .06, 0), .25, plain(const Color(0xFFFFD3DE)));
      });
    case 6:
      ears(.48, -.6, (s) => c.drawCircle(Offset.zero, .36, paint(base)), swing: .3);
    case 7:
      ears(.6, -.62, (s) {
        final e = Path()
          ..moveTo(-s * .3, .1)
          ..quadraticBezierTo(s * .05, -.42, s * .34, -.36)
          ..quadraticBezierTo(s * .52, -.02, s * .28, .34)
          ..close();
        c.drawPath(e, paint(shade(base, -.08)));
        c.drawPath(e.shift(Offset(s * .02, .06)), plain(const Color(0xFFFF7FA0)));
      });
    case 9:
      pointEars(base, const Color(0xFFFFC3CF), tall: .95);
    case 10:
      for (final (x, a) in const [(-.1, -.4), (.02, 0.0), (.13, .4)]) {
        c.save();
        c.translate(x, -.76);
        c.rotate(a + pose.ear);
        c.drawOval(_oval(0, -.14, .15, .4), plain(const Color(0xFFFFB52E)));
        c.restore();
      }
    case 11:
      roundEars(.66, -.6, .28, base, const Color(0xFFFFE2C4));
  }

  // Head.
  final head = Path()
    ..moveTo(0, -.8)
    ..cubicTo(.62, -.8, .96, -.42, .96, .08)
    ..cubicTo(.96, .62, .56, .9, 0, .9)
    ..cubicTo(-.56, .9, -.96, .62, -.96, .08)
    ..cubicTo(-.96, -.42, -.62, -.8, 0, -.8)
    ..close();
  c.drawPath(head, paint(base));
  if (flat != null) {
    if (kind == 8) ears(.8, -.42, (s) => c.drawOval(_oval(s * .08, .42, .46, 1), fill(flat)));
    c.restore();
    return;
  }

  // Markings.
  c.save();
  c.clipPath(head);
  switch (kind) {
    case 1:
      for (final s in [-1.0, 1.0]) {
        c.save();
        c.translate(s * .42, .02);
        c.rotate(s * .5);
        c.drawOval(_oval(0, .02, .5, .64), fill(const Color(0xFF3B3546)));
        c.restore();
      }
    case 2:
      for (final s in [-1.0, 1.0]) c.drawCircle(Offset(s * .32, -.08), .46, fill(const Color(0xFFF7D3AE)));
      c.drawOval(_oval(0, .46, 1.3, .84), fill(const Color(0xFFF7D3AE)));
    case 3:
      for (final s in [-1.0, 1.0]) {
        c.drawPath(
            Path()
              ..moveTo(s * 1.1, .02)
              ..quadraticBezierTo(s * .4, .02, 0, .3)
              ..lineTo(0, 1)
              ..lineTo(s * 1.1, 1)
              ..close(),
            fill(const Color(0xFFFFF4EA)));
      }
    case 8:
      c.drawOval(_oval(.46, -.12, .78, .92), fill(const Color(0xFFC98A56)));
      c.drawOval(_oval(0, .5, .96, .66), fill(const Color(0xFFFFF9F0)));
    case 0 || 9 || 11:
      if (kind != 0) {
        final st = kind == 9 ? const Color(0xFF66749A) : const Color(0xFF57301F);
        for (final x in [-.24, 0.0, .24]) {
          c.drawPath(polygon([Offset(x - .07, -.9), Offset(x + .07, -.9), Offset(x * .8, x == 0 ? -.34 : -.42)]), fill(st));
        }
        for (final s in [-1.0, 1.0]) {
          for (final y in [.1, .36]) {
            c.drawPath(polygon([Offset(s, y - .07), Offset(s, y + .09), Offset(s * .7, y + .04)]), fill(st));
          }
        }
      }
      for (final s in [-1.0, 1.0]) c.drawCircle(Offset(s * .2, .44), .29, fill(const Color(0xFFFFF7EC)));
      c.drawOval(_oval(0, .66, .5, .4), fill(const Color(0xFFFFF7EC)));
    case 6:
      c.drawOval(_oval(0, .62, 1.5, .8), fill(const Color(0xFFD8F2B4)));
  }
  c.restore();
  if (kind == 8) {
    ears(.8, -.42, (s) => c.drawOval(_oval(s * .08, .42, .46, 1), _fur(const Color(0xFFA9683C))));
  }

  // Cheeks.
  for (final s in [-1.0, 1.0]) {
    c.drawOval(_oval(s * .66, .34, .3, .2), fill(alpha(const Color(0xFFFF5F7E), .26 + .2 * pose.joy)));
  }

  // Eyes: wide open, then shutting into happy arcs.
  final ex = kind == 6 ? .48 : (kind == 2 ? .33 : .41), ey = kind == 6 ? -.6 : -.04;
  final open = clamp01(1 - pose.blink) * clamp01(1 - pose.joy * 1.8);
  for (final s in [-1.0, 1.0]) {
    c.save();
    c.translate(s * ex, ey);
    if (open < .12) {
      final up = pose.joy > .3 ? -.15 : .06;
      final line = kind == 1 ? _white : _ink;
      c.drawPath(
          Path()
            ..moveTo(-.17, up < 0 ? .06 : 0)
            ..quadraticBezierTo(0, up * 1.5, .17, up < 0 ? .06 : 0),
          stroke(line, .075));
    } else {
      c.scale(1, open);
      c.drawOval(_oval(0, 0, .44, .5), fill(_white));
      c.translate(pose.look.dx * .055, pose.look.dy * .06);
      c.drawOval(_oval(0, .01, .34, .41), fill(const Color(0xFF7A4A2C)));
      c.drawOval(_oval(0, 0, .25, .32), fill(_ink));
      c.drawCircle(const Offset(-.06, -.09), .07, fill(_white));
      c.drawCircle(const Offset(.07, .09), .035, fill(alpha(_white, .8)));
    }
    c.restore();
  }
  if (pose.sad) {
    for (final s in [-1.0, 1.0]) {
      c.drawLine(Offset(s * (ex - .16), ey - .4), Offset(s * (ex + .16), ey - .3), stroke(dark, .075));
    }
  }

  // Mouth.
  final my = switch (kind) { 6 => .2, 7 => .56, 5 => .5, _ => .44 }, mw = kind == 6 ? .42 : .24;
  if (kind == 10) {
    final g = .05 + .13 * pose.joy;
    c.drawPath(polygon([Offset(-.17, .3 + g), Offset(.17, .3 + g), Offset(0, .5 + g)]), fill(const Color(0xFFE07A17)));
    c.drawPath(
        Path()
          ..moveTo(-.22, .32)
          ..quadraticBezierTo(0, .06, .22, .32)
          ..quadraticBezierTo(0, .46, -.22, .32)
          ..close(),
        fill(const Color(0xFFFF9A2B)));
  } else if (pose.sad) {
    c.drawPath(
        Path()
          ..moveTo(-.18, my + .2)
          ..quadraticBezierTo(0, my, .18, my + .2),
        stroke(_ink, .07));
  } else {
    final h = .16 + (kind == 5 || kind == 7 ? .15 : .23) * pose.joy, w = mw * (1 + .2 * pose.joy);
    final m = Path()
      ..moveTo(-w, my)
      ..quadraticBezierTo(0, my + .1, w, my)
      ..quadraticBezierTo(w * .8, my + h * 1.15, 0, my + h * 1.15)
      ..quadraticBezierTo(-w * .8, my + h * 1.15, -w, my)
      ..close();
    c.drawPath(m, fill(const Color(0xFF7A2A3A)));
    c.save();
    c.clipPath(m);
    c.drawOval(_oval(0, my + h * 1.2, w * 1.5, h * .95), fill(_tongue));
    c.restore();
    c.drawPath(m, stroke(_ink, .05));
  }

  // Nose.
  switch (kind) {
    case 7:
      c.drawOval(_oval(0, .33, .6, .42), fill(const Color(0xFFFF7FA0)));
      for (final s in [-1.0, 1.0]) c.drawOval(_oval(s * .12, .33, .1, .17), fill(const Color(0xFFB8436A)));
    case 5:
      c.drawRRect(RRect.fromRectAndRadius(_oval(0, .2, .34, .5), const Radius.circular(.17)), fill(const Color(0xFF453E52)));
      c.drawOval(_oval(-.05, .06, .11, .13), fill(alpha(_white, .45)));
    case 6 || 10:
      if (kind == 6) {
        for (final s in [-1.0, 1.0]) c.drawCircle(Offset(s * .09, .04), .03, fill(dark));
      }
    default:
      final col = switch (kind) { 4 || 9 => const Color(0xFFFF7E98), 0 || 11 => const Color(0xFFB4533F), _ => _ink };
      final n = Path()
        ..moveTo(-.15, .2)
        ..quadraticBezierTo(0, .12, .15, .2)
        ..quadraticBezierTo(.12, .36, 0, .38)
        ..quadraticBezierTo(-.12, .36, -.15, .2)
        ..close();
      c.drawPath(n, fill(col));
      c.drawOval(_oval(-.04, .21, .1, .05), fill(alpha(_white, .55)));
  }

  // Paws (wings for the chick) that go up when it is happy.
  if (pose.wave > .02) {
    final col = switch (kind) { 1 => const Color(0xFF3B3546), 10 => const Color(0xFFFFC83A), _ => shade(base, -.06) };
    for (final s in [-1.0, 1.0]) {
      c.save();
      c.translate(s * .78, .92 - .3 * pose.wave);
      c.rotate(s * (.5 - .5 * pose.wave));
      final k = clamp01(pose.wave * 1.6);
      c.drawOval(_oval(0, 0, .42 * k, .46 * k), fill(shade(col, -.22)));
      c.drawOval(_oval(0, -.02, .37 * k, .41 * k), fill(col));
      if (kind != 10) {
        final pad = kind == 1 ? const Color(0xFF8B8199) : const Color(0xFFFF9DB0);
        c.drawOval(_oval(0, .05 * k, .17 * k, .13 * k), fill(pad));
        for (final x in [-.1, 0.0, .1]) c.drawCircle(Offset(x * k, (-.09 - (x == 0 ? .03 : 0)) * k), .038 * k, fill(pad));
      }
      c.restore();
    }
  }
  c.restore();
}

double _bump(double x) => x <= 0 || x >= 1 ? 0 : sin(pi * x);
double _ramp(double x) => x <= 0 ? 0 : (x >= 1 ? 1 : x * x * (3 - 2 * x));

/// A living animal standing at [p]: it breathes, sways, blinks, looks around
/// and hops now and then. [t] is the clock, [seed] keeps neighbors out of step,
/// [cheer] is the time since it was last made happy and [party] keeps it hopping.
void zooAnimal(Canvas c, Offset p, double r, int kind, double t,
    {int seed = 0, double cheer = 99, bool party = false, Offset? watch}) {
  final ph = seed * 1.37;
  // A hop every few seconds, right away after a cheer, and nonstop at a party.
  final every = party ? .95 : 4.6 + seed % 3 * .7;
  final idle = (t + ph * 1.9) % every;
  final hopAt = cheer < 1.7 ? cheer % .85 : idle;
  final q = hopAt / (cheer < 1.7 || party ? .85 : .95);
  final power = cheer < 1.7 || party ? 1.0 : .7;
  final air = q > .2 && q < .8 ? (q - .2) / .6 : 0.0;
  final up = 4 * air * (1 - air) * power;
  final squash = (_bump(q / .22) * .13 + _bump((q - .78) / .22) * .15) * power;
  final stretch = _bump(air) * .07 * power;
  final breath = sin(t * 2.5 + ph) * .022;
  final sx = 1 + squash - stretch - breath, sy = 1 - squash + stretch + breath;

  // Joy rises and falls smoothly around each hop.
  var joy = party ? 1.0 : _ramp(idle / .25) * _ramp((1.5 - idle) / .4) * .95;
  if (cheer < 2.2) joy = max(joy, _ramp((2.2 - cheer) / .45));
  final sway = sin(t * 1.5 + ph) * .06 + sin(t * 9 + ph) * .05 * joy;
  final b = (t + ph * 2.3) % 3.4;
  final blink = max(_bump(b / .17), seed.isEven ? _bump((b - .24) / .17) : 0.0);
  final ear = sin(t * 2.1 + ph) * .07 + sin(t * 15 + ph) * .13 * _bump(((t + ph) % 2.9) / .6) - up * .16;
  var look = Offset(_ramp(sin(t * .9 + ph) * 1.5 + .5) * 2 - 1, sin(t * .7 + ph * 2) * .5);
  if (watch != null && (watch - p).distance > r) look = (watch - p) / (watch - p).distance;

  // Shadow on the tile: smaller while in the air.
  final foot = p + Offset(0, r * .95);
  c.drawOval(Rect.fromCenter(center: foot, width: r * (1.5 - .5 * up), height: r * (.26 - .1 * up)), fill(alpha(_ink, .2 - .07 * up)));
  c.save();
  c.translate(foot.dx + sin(t * 1.5 + ph) * r * .04, foot.dy - up * r * .42);
  c.rotate(sway);
  c.scale(sx, sy);
  zooHead(c, Offset(0, -r * .95), r, kind,
      pose: ZooPose(joy: joy, blink: blink, ear: ear, look: look, wave: joy * (.78 + .22 * sin(t * 11 + ph))));
  c.restore();
}
