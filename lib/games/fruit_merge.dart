import 'dart:math';
import 'package:flutter/material.dart';
import '../core/art.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const fruitDef = GameDef(
  id: 'fruit',
  title: 'Fruit Merge',
  color: Color(0xFFFF8C5A),
  card: Color(0xFFFFE3A2),
  ink: Color(0xFFDF453D),
  goal: 'Join fruit until the big one appears',
  howTo: [
    'Move your finger to aim, then let go to drop the fruit.',
    'Two equal fruits that touch turn into the next bigger one.',
    'Make the target fruit. Do not let the pile stay above the dashed line.',
  ],
  create: FruitGame.new,
  thumb: _thumb,
);

const _kinds = [0, 14, 2, 7, 8, 3, 4, 6, 9];
const _rad = [.05, .066, .084, .103, .124, .148, .176, .205, .245];

class _F {
  _F(this.rank, this.p) : q = p;
  int rank;
  Offset p, q; // now, previous
  double a = 0, pop = 0, born = 0, over = 0;
  bool dead = false;
}

class FruitGame extends MiniGame {
  final _f = <_F>[];
  late int _target;
  int _cur = 0, _next = 0, _top = 0, _drops = 0, _score = 0;
  double _aim = 0, _coolUntil = 0, _acc = 0;
  late Rect box;
  bool _made = false;
  int _pops = 1;

  @override
  Color get bg => const Color(0xFFFFE7C7);
  @override
  bool get realtime => true;

  @override
  void start() {
    _target = spec.lerpInt(4.6, 8);
    _cur = _roll();
    _next = _roll();
  }

  int _roll() => rng.nextInt(min(5, 3 + _drops ~/ 6));
  double r(int k) => box.width * _rad[k];

  @override
  void layout() {
    final h = size.height - 74, w = min(size.width - 28, h * .72);
    final old = _f.isEmpty ? null : box;
    box = Rect.fromLTWH((size.width - w) / 2, 66, w, h);
    _aim = box.center.dx;
    if (old != null) {
      for (final f in _f) {
        f.p = f.q = Offset(box.left + (f.p.dx - old.left) / old.width * box.width, box.bottom - (old.bottom - f.p.dy) / old.width * box.width);
      }
    }
  }

  double get _line => box.top + box.height * .13;

  @override
  List<Chip2> chips() => [Chip2('Score', '$_score', color: const Color(0xFFD9480F)), Chip2('Best', '${max(host.best, _score)}')];

  @override
  void onDown(Offset p) => _aim = p.dx;
  @override
  void onMove(Offset p) => _aim = p.dx;
  @override
  void onUp(Offset p) {
    _aim = p.dx;
    _drop();
  }

  void _drop() {
    if (time < _coolUntil || _made) return;
    final x = _aim.clamp(box.left + r(_cur) + 1, box.right - r(_cur) - 1).toDouble();
    _f.add(_F(_cur, Offset(x + (rng.nextDouble() - .5) * .6, box.top - 20))
      ..pop = 1
      ..born = time);
    _cur = _next;
    _drops++;
    _next = _roll();
    _coolUntil = time + .48;
    sfx(Sfx.pop);
    buzz();
  }

  @override
  void update(double dt) {
    _acc += dt;
    const h = 1 / 120;
    while (_acc >= h) {
      _acc -= h;
      _step(h);
    }
    for (final f in _f) {
      f.pop = min(1, f.pop + dt / .22);
      final above = f.p.dy - r(f.rank) < _line && time - f.born > 1.2;
      f.over = above && (f.p - f.q).distance < 1.2 ? f.over + dt : max(0, f.over - dt * 2);
      if (f.over > 1.8 && !over && !_made) lose('The basket is full');
    }
  }

  void _step(double h) {
    final g = box.width * 5.2;
    for (final f in _f) {
      final v = (f.p - f.q) * .9985;
      f.q = f.p;
      f.p += v + Offset(0, g * h * h);
    }
    for (var it = 0; it < 5; it++) {
      for (var i = 0; i < _f.length; i++) {
        final a = _f[i], ra = r(a.rank);
        for (var j = i + 1; j < _f.length; j++) {
          final b = _f[j], rb = r(b.rank), d = b.p - a.p, m = ra + rb;
          if (d.dx.abs() > m || d.dy.abs() > m) continue;
          final l2 = d.distanceSquared;
          if (l2 >= m * m || l2 == 0) continue;
          if (a.rank == b.rank && !a.dead && !b.dead && it == 0 && a.rank < 8) {
            a.dead = b.dead = true;
            continue;
          }
          final l = sqrt(l2), n = d / l, push = (m - l) * .5;
          final wa = rb * rb / (ra * ra + rb * rb), wb = 1 - wa;
          a.p -= n * (push * 2 * wa * .9);
          b.p += n * (push * 2 * wb * .9);
          // Friction along the contact.
          final t = Offset(-n.dy, n.dx), rel = (a.p - a.q) - (b.p - b.q), s = rel.dx * t.dx + rel.dy * t.dy;
          a.p -= t * (s * .04);
          b.p += t * (s * .04);
          a.a += s / ra * .1;
          b.a += s / rb * .1;
        }
        if (a.p.dx < box.left + ra) a.p = Offset(box.left + ra, a.p.dy);
        if (a.p.dx > box.right - ra) a.p = Offset(box.right - ra, a.p.dy);
        if (a.p.dy > box.bottom - ra) {
          a.p = Offset(a.p.dx - (a.p.dx - a.q.dx) * .05, box.bottom - ra);
          a.a += (a.p.dx - a.q.dx) / ra * .2;
        }
      }
    }
    // Fast corrections must not turn into explosions.
    for (final f in _f) {
      final v = f.p - f.q, lim = box.width * .02;
      if (v.distance > lim) f.q = f.p - v / v.distance * lim;
    }
    final dead = _f.where((f) => f.dead).toList();
    if (dead.isEmpty) return;
    for (var i = 0; i < dead.length; i++) {
      final a = dead[i];
      if (!a.dead) continue;
      for (var j = i + 1; j < dead.length; j++) {
        final b = dead[j];
        if (!b.dead || a.rank != b.rank || (a.p - b.p).distance > r(a.rank) * 2.2) continue;
        a.dead = b.dead = false;
        _f.remove(a);
        _f.remove(b);
        _merge(a, b);
        break;
      }
      a.dead = false;
    }
  }

  void _merge(_F a, _F b) {
    final m = (a.p + b.p) / 2, k = a.rank + 1;
    _f.add(_F(k, m)..born = min(a.born, b.born));
    _score += k * (k + 1) ~/ 2 * 2;
    _top = max(_top, k);
    sfx(Sfx.merge(k));
    buzz(k > 4 ? 2 : 1);
    fx.burst(m, fruitColors[_kinds[k]], n: 8 + k * 2, speed: 120.0 + k * 20);
    if (k > 4) fx.ring(m, Colors.white, size: r(k) * 1.7);
    host.submitBest(_score);
    if (k >= _target && !_made) {
      _made = true;
      fx.say('You did it!', m, Pal.coral, size: 34);
      after(.8, () => win(stars: _drops < pow(2, _target) * .42 ? 3 : (_drops < pow(2, _target) * .6 ? 2 : 1), note: 'Done with $_drops drops'));
    }
    refresh();
  }

  @override
  bool hint() {
    if (time < _coolUntil || _made) return false;
    // Aim for an equal fruit that lies open to the sky.
    _F? best;
    for (final f in _f) {
      if (f.rank != _cur) continue;
      final open = !_f.any((o) => o != f && o.p.dy < f.p.dy && (o.p.dx - f.p.dx).abs() < r(o.rank) * .8);
      if (open && (best == null || f.p.dy < best.p.dy)) best = f;
    }
    if (best == null) {
      // Otherwise drop on the lowest spot.
      var bx = box.center.dx, by = -1.0;
      for (var x = box.left + r(_cur) + 2; x < box.right - r(_cur); x += 8) {
        var y = box.bottom;
        for (final f in _f) if ((f.p.dx - x).abs() < r(f.rank) + r(_cur) * .5) y = min(y, f.p.dy - r(f.rank));
        if (y > by) {
          by = y;
          bx = x;
        }
      }
      _aim = bx;
    } else {
      _aim = best.p.dx;
    }
    _drop();
    return true;
  }

  @override
  List<Tool> tools() => [
        hintTool(label: 'Smart drop'),
        Tool(Icons.cleaning_services_rounded, 'Clear small', () {
          if (!ready || _f.isEmpty) return;
          _pops--;
          for (final f in _f.where((f) => f.rank < 2).toList()) {
            fx.burst(f.p, fruitColors[_kinds[f.rank]], n: 8);
            _f.remove(f);
          }
          sfx(Sfx.clear);
          refresh();
        }, badge: '1', enabled: _pops > 0),
      ];

  void _draw(Canvas c, int k, Offset p, double s, double a) =>
      at(c, p, s, () => fruit(c, Offset.zero, r(k) * const [1, 1.02, 1.03, 1.05, 1, 1, 1.0, 1, 1][k], _kinds[k], face: true), angle: a);

  @override
  void paint(Canvas c) {
    final k0 = appear(0);
    if (k0 <= 0) return;
    at(c, box.center, k0, () {
      final b = box.shift(-box.center);
      rr(c, b.inflate(10).translate(0, 5), 26, const Color(0xFFC9803F));
      rr(c, b.inflate(10), 26, const Color(0xFFE9A35F));
      rr(c, b.inflate(1), 18, const Color(0xFFFFF7E6));
      for (var i = 1; i < 6; i++) {
        c.drawLine(Offset(b.left + b.width * i / 6, b.top + 12), Offset(b.left + b.width * i / 6, b.bottom - 12), stroke(const Color(0xFFFCEBCB), 6));
      }
    });
    final danger = _f.any((f) => f.over > .3);
    for (var x = box.left + 8; x < box.right - 8; x += 18) {
      final a = clamp01((time - .4 - (x - box.left) / box.width * .3) * 5);
      c.drawLine(Offset(x, _line), Offset(min(x + 9, box.right - 8), _line), stroke(alpha(Pal.coral, a * (danger ? .6 + .4 * sin(time * 12) : .45)), 3));
    }
    // Growth chart of the fruits, up to the target.
    final n = _target + 1, u = min(34.0, (size.width - 24) / n);
    for (var i = 0; i < n; i++) {
      final p = Offset(size.width / 2 + (i - (n - 1) / 2) * u, 24), k = appear(i + 2, step: .05);
      final last = i == _target;
      if (last) c.drawCircle(p, u * .48 * k, fill(alpha(Pal.sun, .55 + .3 * sin(time * 4))));
      if (k > 0) at(c, p, k, () => fruit(c, Offset.zero, u * (last ? .36 : .3), _kinds[i]));
      if (i > _top && i > 3 && !last) c.drawCircle(p, u * .36, fill(alpha(bg, .62)));
    }
    c.save();
    c.clipRect(Rect.fromLTRB(0, 0, size.width, box.bottom + 2));
    for (final f in _f) _draw(c, f.rank, f.p, .55 + .45 * backOut(f.pop), f.a);
    c.restore();
    if (time > .7 && !over && !_made) {
      final x = _aim.clamp(box.left + r(_cur), box.right - r(_cur)).toDouble();
      final k = clamp01((time - _coolUntil) / .15 + .4);
      c.drawLine(Offset(x, box.top + 10), Offset(x, box.bottom - 10), stroke(alpha(const Color(0xFFE9A35F), .35), 3));
      _draw(c, _cur, Offset(x, box.top + 2), k, 0);
      final np = Offset(box.right - 14, box.top + 16);
      c.drawCircle(np, 19, fill(Colors.white));
      fruit(c, np, 12, _kinds[_next]);
    }
  }
}

void _thumb(Canvas c, Size s) {
  final w = s.width;
  fruit(c, Offset(w * .66, s.height * .66), w * .3, 9, face: true);
  fruit(c, Offset(w * .23, s.height * .72), w * .18, 6, face: true);
  fruit(c, Offset(w * .3, s.height * .3), w * .15, 3, face: true);
  fruit(c, Offset(w * .72, s.height * .2), w * .1, 14, face: true);
  fruit(c, Offset(w * .52, s.height * .16), w * .07, 0);
}
