import 'dart:math';
import 'dart:ui';

/// A round body. Lengths are in field widths, so physics is the same on
/// every screen.
class Disc {
  Disc(this.p, this.r, this.kind, {this.mass = 1});
  Offset p, v = Offset.zero;
  final double r, mass;
  final int kind;
  bool out = false;

  // Orientation of a painted spot, for rolling balls.
  double sx = 0, sy = 0, sz = 1, spin = 0;

  Disc copy() => Disc(p, r, kind, mass: mass)
    ..v = v
    ..out = out;

  void roll(Offset d) {
    final l = d.distance;
    if (l < 1e-7) return;
    // Rodrigues rotation around the axis in the table plane.
    final a = l / r, ax = -d.dy / l, ay = d.dx / l, c = cos(a), s = sin(a), k = (ax * sx + ay * sy) * (1 - c);
    final nx = sx * c + ay * sz * s + ax * k, ny = sy * c - ax * sz * s + ay * k, nz = sz * c + (ax * sy - ay * sx) * s;
    sx = nx;
    sy = ny;
    sz = nz;
  }
}

/// Discs sliding on a flat field with friction.
class DiscWorld {
  DiscWorld(this.discs, {required this.friction, this.bounce = .93, required this.walls, this.onHit});
  final List<Disc> discs;
  final double friction, bounce;

  /// Keeps a disc inside the field; returns the strength of a wall hit or 0.
  final double Function(Disc d) walls;
  final void Function(Disc a, Disc b, double speed)? onHit;
  double _left = 0;

  bool get still => discs.every((d) => d.out || d.v == Offset.zero);

  void advance(double dt, [double h = 1 / 240]) {
    _left += dt;
    while (_left >= h) {
      _left -= h;
      step(h);
    }
  }

  void step(double h) {
    for (final d in discs) {
      if (d.out || d.v == Offset.zero) continue;
      final s = d.v.distance, n = s - (friction + s * .32) * h;
      if (n <= .004) {
        d.v = Offset.zero;
        continue;
      }
      d.v = d.v * (n / s);
      d.p += d.v * h;
      d.roll(d.v * h);
      d.spin += d.v.dx * h * 4;
    }
    for (var i = 0; i < discs.length; i++) {
      final a = discs[i];
      if (a.out) continue;
      for (var j = i + 1; j < discs.length; j++) {
        final b = discs[j];
        if (b.out || (a.v == Offset.zero && b.v == Offset.zero)) continue;
        final d = b.p - a.p, m = a.r + b.r;
        if (d.dx.abs() > m || d.dy.abs() > m) continue;
        final l = d.distance;
        if (l >= m || l == 0) continue;
        final n = d / l, tot = a.mass + b.mass, push = m - l;
        a.p -= n * (push * b.mass / tot);
        b.p += n * (push * a.mass / tot);
        final rel = (a.v - b.v).dx * n.dx + (a.v - b.v).dy * n.dy;
        if (rel <= 0) continue;
        final imp = rel * (1 + bounce) / tot;
        a.v -= n * (imp * b.mass);
        b.v += n * (imp * a.mass);
        onHit?.call(a, b, rel);
      }
    }
    for (final d in discs) if (!d.out) walls(d);
  }
}
