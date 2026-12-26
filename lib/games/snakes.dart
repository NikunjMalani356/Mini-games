import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const snakesDef = GameDef(
  id: 'snakes',
  title: 'Snakes',
  shelf: Shelf.arcade,
  color: Color(0xFF2FAE72),
  goal: 'Eat, grow and outsmart the others',
  howTo: [
    'Drag anywhere to steer your snake.',
    'Eat the glowing dots to grow. Reach the target length to win.',
    'Never run your head into another snake. Cut them off and they turn into food.',
  ],
  create: SnakesGame.new,
  thumb: _thumb,
);

class _Snake {
  _Snake(this.color, this.color2, this.head, this.dir, this.len);
  final Color color, color2;
  Offset head;
  double dir, len;
  final trail = <Offset>[]; // newest first, evenly spaced
  double want = 0, think = 0, safe = 0;
  bool dead = false;
  double get r => 9 + min(9, len * .06);
  int get pts => (len * 1.0).round() + 6;
}

class _Dot {
  _Dot(this.p, this.c, this.v);
  Offset p;
  final Color c;
  final double v; // food value
}

class SnakesGame extends MiniGame {
  static const gap = 6.0;
  late double world;
  late _Snake _me;
  final bots = <_Snake>[];
  final dots = <_Dot>[];
  late int _goal;
  late int _lives, _maxL;
  Offset? _from;
  Offset _cam = Offset.zero;
  double _boost = 0, _deadAt = -1;
  int _eaten = 0, _shown = 0;

  @override
  Color get bg => const Color(0xFF16233B);
  @override
  bool get realtime => true;
  @override
  int get lives => _lives;
  @override
  int get maxLives => _maxL;

  @override
  void start() {
    world = 620.0 + spec.t * 380;
    _goal = spec.lerpInt(35, 170);
    _lives = _maxL = 3 - spec.diff.index ~/ 2;
    _me = _spawn(Pal.sun, Pal.orange, 12, Offset.zero);
    for (var i = 0; i < spec.lerpInt(3, 12); i++) _bot();
    for (var i = 0; i < 170; i++) _food();
  }

  _Snake _spawn(Color a, Color b, double len, Offset p) {
    final s = _Snake(a, b, p, rng.nextDouble() * 2 * pi, len)..safe = 2;
    for (var i = 0; i < s.pts; i++) s.trail.add(p - Offset.fromDirection(s.dir, i * gap));
    s.want = s.dir;
    return s;
  }

  void _bot() {
    Offset p;
    var tries = 0;
    do {
      p = Offset.fromDirection(rng.nextDouble() * 2 * pi, world * (.3 + .6 * sqrt(rng.nextDouble())));
    } while ((p - _me.head).distance < 330 && ++tries < 30);
    final c = Pal.pieces[[0, 1, 3, 4, 6, 7][rng.nextInt(6)]];
    bots.add(_spawn(c, shade(c, .4), 14 + rng.nextDouble() * spec.lerp(16, 90), p));
  }

  void _food([Offset? at0, Color? c, double v = 1]) => dots.add(_Dot(
      at0 ?? Offset.fromDirection(rng.nextDouble() * 2 * pi, world * .96 * sqrt(rng.nextDouble())), c ?? Pal.pieces[rng.nextInt(8)], v));

  @override
  List<Chip2> chips() => [Chip2('Length', '${_me.len.round()} / $_goal', color: Pal.sun), Chip2('Snakes', '${bots.length}')];

  @override
  void onDown(Offset p) => _from = p;
  @override
  void onMove(Offset p) {
    if (_from == null) return;
    final d = p - _from!;
    if (d.distance < 8) return;
    _me.want = d.direction;
    if (d.distance > 46) _from = p - d / d.distance * 46;
  }

  @override
  void onUp(Offset p) => _from = null;

  @override
  List<Tool> tools() => [
        Tool(Icons.bolt_rounded, 'Boost', () {
          if (!ready || _me.len < 14 || _boost > 0) return;
          _boost = 1.3;
          _me.len -= 2;
          sfx(Sfx.whoosh);
          refresh();
        }, color: Pal.sun),
      ];

  double _turn(double a, double b, double m) {
    var d = (b - a) % (2 * pi);
    if (d > pi) d -= 2 * pi;
    return a + d.clamp(-m, m);
  }

  void _think(_Snake s, double dt) {
    s.think -= dt;
    // Look ahead for walls and bodies.
    final look = s.r * (4 + spec.t * 5);
    bool blocked(double a) {
      final p = s.head + Offset.fromDirection(a, look), q = s.head + Offset.fromDirection(a, look * .5);
      if (p.distance > world - 10) return true;
      for (final o in [_me, ...bots]) {
        if (o == s || o.dead) continue;
        for (var i = 0; i < min(o.trail.length, o.pts); i += 3) {
          final t = o.trail[i], m = o.r + s.r + 6;
          if ((t - p).distanceSquared < m * m || (t - q).distanceSquared < m * m) return true;
        }
      }
      return false;
    }

    if (blocked(s.dir)) {
      if (rng.nextDouble() < .35 + spec.t * .65) {
        for (final k in [.7, -.7, 1.4, -1.4, 2.2, -2.2]) {
          if (!blocked(s.dir + k)) {
            s.want = s.dir + k;
            s.think = .25;
            return;
          }
        }
      }
    }
    if (s.think > 0) return;
    s.think = .3 + rng.nextDouble() * .4;
    // Strong bots sometimes try to cut across the player.
    final toMe = _me.head - s.head;
    if (_deadAt < 0 && toMe.distance < 260 && rng.nextDouble() < spec.t * .55) {
      s.want = (_me.head + Offset.fromDirection(_me.dir, 90) - s.head).direction;
      return;
    }
    _Dot? best;
    var bd = 1e9;
    for (final d in dots) {
      final v = (d.p - s.head).distance / d.v;
      if (v < bd) {
        bd = v;
        best = d;
      }
    }
    s.want = best == null ? rng.nextDouble() * 6 : (best.p - s.head).direction;
  }

  void _move(_Snake s, double dt, double speed) {
    s.dir = _turn(s.dir, s.want, dt * (5.2 - min(2.2, s.len * .015)));
    s.head += Offset.fromDirection(s.dir, speed * dt);
    s.safe = max(0, s.safe - dt);
    while (s.trail.isEmpty || (s.head - s.trail.first).distance >= gap) {
      final d = s.trail.isEmpty ? Offset.zero : s.head - s.trail.first;
      s.trail.insert(0, s.trail.isEmpty ? s.head : s.trail.first + d / d.distance * gap);
    }
    if (s.trail.length > s.pts) s.trail.length = s.pts;
  }

  void _die(_Snake s) {
    s.dead = true;
    for (var i = 0; i < min(s.trail.length, s.pts); i += 3) {
      _food(s.trail[i] + Offset(rng.nextDouble() * 10 - 5, rng.nextDouble() * 10 - 5), s.color, 2);
    }
  }

  @override
  void update(double dt) {
    if (time < .8) return;
    const speed = 135.0;
    _boost = max(0, _boost - dt);
    if (_deadAt < 0 && !over) {
      _move(_me, dt, speed * (_boost > 0 ? 1.8 : 1.06));
    } else if (_deadAt >= 0 && time - _deadAt > 1.1 && _lives > 0) {
      _me = _spawn(Pal.sun, Pal.orange, max(12, _me.len * .7), Offset.zero);
      _deadAt = -1;
      fx.say('Go!', mid, Colors.white, size: 40);
      refresh();
    }
    for (final b in bots) {
      _think(b, dt);
      _move(b, dt, speed * spec.lerp(.82, 1.08));
    }
    final all = [if (_deadAt < 0) _me, ...bots];
    for (final s in all) {
      for (var i = dots.length - 1; i >= 0; i--) {
        final d = dots[i], dist = (d.p - s.head).distance;
        if (dist < s.r + 26) d.p += (s.head - d.p) * min(1, dt * 9);
        if (dist < s.r + 5) {
          dots[i] = dots.last;
          dots.removeLast();
          s.len += d.v * .5;
          if (s == _me) {
            _eaten++;
            if (_eaten.isEven) sfx(Sfx.merge(_eaten ~/ 2 % 8), volume: .5);
          }
        }
      }
    }
    while (dots.length < 170) _food();
    for (final s in all) {
      if (s.dead || s.safe > 0) continue;
      var hit = s.head.distance > world;
      for (final o in all) {
        if (hit) break;
        if (o == s || o.safe > 0) continue;
        final m = (o.r + s.r) * .82;
        for (var i = 0; i < min(o.trail.length, o.pts); i += 2) {
          if ((o.trail[i] - s.head).distanceSquared < m * m) {
            hit = true;
            break;
          }
        }
      }
      if (!hit || over) continue;
      _die(s);
      final sp = s.head - _cam + mid;
      if (s == _me) {
        _deadAt = time;
        _lives--;
        fx.burst(sp, _me.color, n: 30, speed: 260);
        fx.shake(16);
        sfx(Sfx.boom);
        buzz(2);
        if (_lives == 0) after(.7, () => lose('Your snake crashed at ${_me.len.round()}'));
        refresh();
      } else if ((Offset.zero & size).contains(sp)) {
        fx.burst(sp, s.color, n: 18);
        sfx(Sfx.shatter);
      }
    }
    if (bots.any((b) => b.dead)) {
      final n = bots.where((b) => b.dead).length;
      bots.removeWhere((b) => b.dead);
      for (var i = 0; i < n; i++) after(2, _bot);
      refresh();
    }
    if (_deadAt < 0) _cam = approachO(_cam, _me.head, dt, 7);
    if (_me.len.round() != _shown) {
      _shown = _me.len.round();
      host.submitBest(_shown);
      refresh();
    }
    if (_me.len >= _goal && !over) {
      fx.say('Huge!', mid, Pal.sun, size: 44);
      win(stars: _lives == _maxL ? 3 : (_lives > 1 ? 2 : 1), note: 'You grew to ${_me.len.round()}');
    }
  }

  @override
  bool hint() {
    _think(_me..think = 0, 0);
    return true;
  }

  void _drawSnake(Canvas c, _Snake s) {
    final n = min(s.trail.length, s.pts), view = (Offset.zero & size).inflate(40);
    final blink = s.safe > 0 && (time * 8).floor().isEven;
    final o = mid - _cam;
    final pa = fill(alpha(s.color, blink ? .5 : 1)), pb = fill(alpha(s.color2, blink ? .5 : 1)), edge = fill(alpha(shade(s.color, -.35), blink ? .3 : 1));
    for (var i = n - 1; i >= 0; i -= 2) {
      final p = s.trail[i] + o;
      if (view.contains(p)) c.drawCircle(p, (s.r + 1.8) * (i > n - 10 ? .55 + .45 * (n - i) / 10 : 1), edge);
    }
    for (var i = n - 1; i >= 0; i--) {
      final p = s.trail[i] + o;
      if (view.contains(p)) c.drawCircle(p, s.r * (i > n - 10 ? .55 + .45 * (n - i) / 10 : 1), (i ~/ 5).isEven ? pa : pb);
    }
    final h = s.head + o;
    if (!view.contains(h)) return;
    c.drawCircle(h, s.r * 1.12, pa);
    for (final k in [-1, 1]) {
      final e = h + Offset.fromDirection(s.dir + k * .75, s.r * .68);
      c.drawCircle(e, s.r * .42, fill(Colors.white));
      c.drawCircle(e + Offset.fromDirection(s.dir, s.r * .14), s.r * .22, fill(Pal.ink));
    }
  }

  @override
  void paint(Canvas c) {
    c.save();
    c.clipRect(Offset.zero & size);
    final z = .4 + .6 * easeOut(time / .9);
    c.translate(mid.dx, mid.dy);
    c.scale(z);
    c.translate(-mid.dx, -mid.dy);
    final o = mid - _cam;
    c.drawRect((Offset.zero & size).inflate(size.width), fill(const Color(0xFF3A1D33)));
    c.drawCircle(o, world, fill(const Color(0xFF1B2C4A)));
    final hex = fill(const Color(0xFF223658));
    const st = 58.0;
    final x0 = ((_cam.dx - size.width) / st).floor(), y0 = ((_cam.dy - size.height) / st).floor();
    for (var y = y0; y < y0 + size.height * 2 / st + 1; y++) {
      for (var x = x0; x < x0 + size.width * 2 / st + 1; x++) {
        final p = Offset((x + (y.isOdd ? .5 : 0)) * st, y * st);
        final q = p + o;
        if (p.distance < world - 24 && q.dx > -30 && q.dy > -30 && q.dx < size.width + 30 && q.dy < size.height + 30) c.drawCircle(q, 23, hex);
      }
    }
    c.drawCircle(o, world, stroke(Pal.coral, 7));
    final view = (Offset.zero & size).inflate(20);
    for (final (i, d) in dots.indexed) {
      final p = d.p + o;
      if (!view.contains(p)) continue;
      final r = 3.4 + d.v * 1.1 + sin(time * 5 + i) * .7;
      c.drawCircle(p, r * 2, fill(alpha(d.c, .22)));
      c.drawCircle(p, r, fill(shade(d.c, .25)));
    }
    for (final b in bots) _drawSnake(c, b);
    if (_deadAt < 0) _drawSnake(c, _me);
    c.restore();
    // Radar.
    final r = Offset(size.width - 46, 46);
    c.drawCircle(r, 36, fill(alpha(Colors.black, .35)));
    c.drawCircle(r, 36, stroke(alpha(Colors.white, .35), 1.5));
    for (final b in bots) c.drawCircle(r + b.head / world * 33, 2.2, fill(b.color));
    c.drawCircle(r + _me.head / world * 33, 3.6, fill(Pal.sun));
  }
}

void _thumb(Canvas c, Size s) {
  final w = s.width;
  c.drawRect(Offset.zero & s, fill(const Color(0xFF1B2C4A)));
  void snake(List<Offset> k, double r, Color a, Color b, double dir) {
    final p = Path()..moveTo(k[0].dx * w, k[0].dy * w);
    p.cubicTo(k[1].dx * w, k[1].dy * w, k[2].dx * w, k[2].dy * w, k[3].dx * w, k[3].dy * w);
    final m = p.computeMetrics().first;
    for (var d = 0.0; d <= m.length; d += r * .35) {
      c.drawCircle(m.getTangentForOffset(d)!.position, r, fill((d / (r * 1.7)).floor().isEven ? a : b));
    }
    final h = k[3] * w;
    c.drawCircle(h, r * 1.12, fill(a));
    for (final q in [-1, 1]) {
      final e = h + Offset.fromDirection(dir + q * .75, r * .65);
      c.drawCircle(e, r * .42, fill(Colors.white));
      c.drawCircle(e + Offset.fromDirection(dir, r * .15), r * .22, fill(Pal.ink));
    }
  }

  for (final (x, y, col) in [(.2, .2, Pal.pink), (.82, .72, Pal.sun), (.5, .1, Pal.mint), (.15, .85, Pal.sky)]) {
    c.drawCircle(Offset(x * w, y * w), w * .05, fill(alpha(col, .3)));
    c.drawCircle(Offset(x * w, y * w), w * .025, fill(col));
  }
  snake(const [Offset(1.1, .1), Offset(.6, .15), Offset(.95, .5), Offset(.68, .42)], w * .08, Pal.sky, shade(Pal.sky, .4), 2.6);
  snake(const [Offset(-.05, .45), Offset(.35, .35), Offset(.1, .95), Offset(.62, .76)], w * .1, Pal.sun, Pal.orange, -.3);
}
