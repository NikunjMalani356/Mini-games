import 'dart:math';
import 'package:flutter/material.dart';
import 'draw.dart';

class _P {
  _P(this.p, this.v, this.c, this.r, this.life, this.kind);
  Offset p, v;
  Color c;
  double r, life, age = 0, rot = 0, spin = 0;
  int kind; // 0 dot, 1 confetti, 2 star, 3 ring
}

class _T {
  _T(this.s, this.p, this.c, this.size);
  String s;
  Offset p;
  Color c;
  double size, age = 0;
}

/// Particles, floating texts and screen shake, drawn above the game.
class Fx {
  final _r = Random();
  final _ps = <_P>[];
  final _ts = <_T>[];
  double _shake = 0;
  bool get busy => _ps.isNotEmpty || _ts.isNotEmpty || _shake > 0;

  Offset get shakeOffset =>
      _shake <= 0 ? Offset.zero : Offset((_r.nextDouble() - .5) * _shake, (_r.nextDouble() - .5) * _shake);

  void shake([double m = 10]) => _shake = max(_shake, m);

  void burst(Offset p, Color c, {int n = 14, double speed = 190, double size = 5, bool stars = false}) {
    for (var i = 0; i < n; i++) {
      final a = _r.nextDouble() * 2 * pi, s = speed * (.35 + _r.nextDouble() * .75);
      _ps.add(_P(p, Offset.fromDirection(a, s), shade(c, _r.nextDouble() * .4), size * (.5 + _r.nextDouble()),
          .45 + _r.nextDouble() * .35, stars ? 2 : 0)
        ..spin = (_r.nextDouble() - .5) * 9);
    }
  }

  void ring(Offset p, Color c, {double size = 40}) => _ps.add(_P(p, Offset.zero, c, size, .45, 3));

  void confetti(Size s) {
    for (var side = 0; side < 2; side++) {
      for (var i = 0; i < 60; i++) {
        final a = side == 0 ? -pi / 3 : -2 * pi / 3;
        final v = Offset.fromDirection(a + (_r.nextDouble() - .5) * .9, s.height * (.75 + _r.nextDouble() * .85));
        _ps.add(_P(Offset(side == 0 ? -10 : s.width + 10, s.height * .75), v,
            Pal.pieces[_r.nextInt(8)], 5 + _r.nextDouble() * 5, 1.7 + _r.nextDouble() * 1.2, 1)
          ..spin = (_r.nextDouble() - .5) * 16
          ..rot = _r.nextDouble() * 6);
      }
    }
  }

  void say(String s, Offset p, Color c, {double size = 26}) => _ts.add(_T(s, p, c, size));

  void clear() {
    _ps.clear();
    _ts.clear();
    _shake = 0;
  }

  void update(double dt) {
    _shake = _shake <= .5 ? 0 : _shake * exp(-9 * dt);
    for (final p in _ps) {
      p.age += dt;
      p.rot += p.spin * dt;
      p.p += p.v * dt;
      p.v = p.kind == 1
          ? Offset(p.v.dx * exp(-1.6 * dt), p.v.dy * exp(-1.6 * dt) + 620 * dt)
          : Offset(p.v.dx * exp(-2.4 * dt), p.v.dy * exp(-2.4 * dt) + 260 * dt);
    }
    _ps.removeWhere((p) => p.age >= p.life);
    for (final t in _ts) t.age += dt;
    _ts.removeWhere((t) => t.age > 1.05);
  }

  void paint(Canvas c) {
    for (final p in _ps) {
      final k = 1 - p.age / p.life;
      switch (p.kind) {
        case 0:
          c.drawCircle(p.p, p.r * k, fill(alpha(p.c, k * 1.5)));
        case 1:
          c.save();
          c.translate(p.p.dx, p.p.dy);
          c.rotate(p.rot);
          c.scale(1, cos(p.rot * 1.7));
          c.drawRect(Rect.fromCenter(center: Offset.zero, width: p.r * 1.5, height: p.r), fill(alpha(p.c, k * 3)));
          c.restore();
        case 2:
          c.drawPath(starPath(p.p, p.r * 1.7 * k, rot: p.rot), fill(alpha(p.c, k * 1.6)));
        default:
          c.drawCircle(p.p, p.r * easeOut(1 - k), stroke(alpha(p.c, k), 5 * k + .5));
      }
    }
    for (final t in _ts) {
      final a = t.age < .7 ? 1.0 : 1 - (t.age - .7) / .35;
      final p = t.p - Offset(0, 46 * easeOut(t.age));
      final sc = backOut(t.age / .22);
      text(c, t.s, p + const Offset(0, 2), t.size, alpha(Pal.ink, a * .45), scale: sc);
      text(c, t.s, p, t.size, alpha(t.c, a), scale: sc);
    }
  }
}
