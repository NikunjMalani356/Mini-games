import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const snakesDef = GameDef(
  id: 'snakes',
  title: 'Snakes',
  color: Color(0xFF2FAE72),
  card: Color(0xFF0E121B),
  ink: Color(0xFFFFBE30),
  goal: 'Grow without end and take the crown',
  howTo: [
    'Drag anywhere to steer your snake.',
    'Eat the glowing dots to grow. There is no last level: get as long as you can.',
    'The longest snake is the one King and wears the crown. Outgrow it to take its place.',
    'Never run your head into another snake. Cut them off and they turn into food.',
  ],
  create: SnakesGame.new,
  thumb: _thumb,
  pops: true,
  endless: true,
);

class _Snake {
  _Snake(this.color, this.color2, this.head, this.dir, this.len);
  final Color color, color2;
  Offset head;
  double dir, len;
  final trail = <Offset>[]; // newest first, evenly spaced
  double want = 0, think = 0, safe = 0;
  bool dead = false;
  double get r => 9 + 12 * (1 - exp(-len / 170));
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
  late int _lives, _maxL;

  /// The longest snake alive. There is always exactly one.
  _Snake? _king;
  double _kingTime = 0;
  int _top = 0, _cuts = 0;
  Offset? _from;
  Offset _cam = Offset.zero;
  double _boost = 0, _deadAt = -1, _zoom = 1;
  int _eaten = 0, _shown = 0, _shownKing = 0;

  @override
  Color get bg => const Color(0xFF16233B);
  @override
  bool get realtime => true;
  @override
  bool get fullScreen => true;

  /// The result of a run is the greatest length it reached.
  @override
  int get softScore => _top;
  @override
  int get lives => _lives;
  @override
  int get maxLives => _maxL;

  @override
  void start() {
    world = 900.0 + spec.t * 300;
    _lives = _maxL = 3 - spec.diff.index ~/ 2;
    _me = _spawn(Pal.sun, Pal.orange, 12, Offset.zero);
    for (var i = 0; i < _crowd; i++) _bot();
    // The first King is already worth chasing.
    bots.first.len = 45 + 60 * spec.t;
    for (var i = 0; i < _meals; i++) _food();
    _crown();
  }

  static const _meals = 260;

  /// The run gets harder the longer it lasts, within what the mode allows.
  double get _heat => min(1, spec.t + min(.35, time / 400));
  int get _crowd => (6 + _heat * 9).round();

  /// Hands the crown to the longest snake. A close race does not flicker.
  void _crown() {
    final all = [if (_deadAt < 0) _me, ...bots.where((b) => !b.dead)];
    if (all.isEmpty) return;
    final top = all.reduce((a, b) => b.len > a.len ? b : a), old = _king;
    final gone = old == null || !all.contains(old);
    if (old == top || (!gone && top.len < old.len + 1)) return;
    _king = top;
    if (time > 1 && top == _me) {
      fx.say('You are the King!', mid - const Offset(0, 110), Pal.sun, size: 34);
      fx.burst(_view(_me.head), Pal.sun, stars: true, n: 22);
      sfx(Sfx.combo);
      buzz(1);
    } else if (old == _me && _deadAt < 0) {
      fx.say('You lost the crown', mid - const Offset(0, 110), Colors.white, size: 24);
      sfx(Sfx.undo, volume: .6);
    }
    refresh();
  }

  /// A place of the world as the board shows it.
  Offset _view(Offset p) => mid + (p - _cam) * _zoom;

  /// A start with room around it.
  Offset _freePlace() {
    var best = Offset.zero, room = -1.0;
    for (var k = 0; k < 24; k++) {
      final p = Offset.fromDirection(rng.nextDouble() * 2 * pi, world * .7 * sqrt(rng.nextDouble()));
      var d = 1e9;
      for (final b in bots) {
        for (var i = 0; i < b.trail.length; i += 4) d = min(d, (b.trail[i] - p).distance);
      }
      if (d > room) {
        room = d;
        best = p;
      }
    }
    return best;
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
    bots.add(_spawn(c, shade(c, .4), 14 + rng.nextDouble() * (16 + 70 * _heat), p));
  }

  void _food([Offset? at0, Color? c, double v = 1]) => dots.add(_Dot(
      at0 ?? Offset.fromDirection(rng.nextDouble() * 2 * pi, world * .96 * sqrt(rng.nextDouble())), c ?? Pal.pieces[rng.nextInt(8)], v));

  @override
  List<Chip2> chips() => [
        Chip2('Length', '${_me.len.round()}', color: Pal.sun),
        Chip2('King', _king == _me ? 'You' : '${_king?.len.round() ?? 0}'),
      ];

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
    final look = s.r * (4 + _heat * 5);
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
      if (rng.nextDouble() < min(.97, .5 + _heat * .5)) {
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
    if (_deadAt < 0 && toMe.distance < 260 && rng.nextDouble() < _heat * .5) {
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
      _me = _spawn(Pal.sun, Pal.orange, max(12, _me.len * .7), _freePlace());
      _deadAt = -1;
      fx.say('Go!', mid, Colors.white, size: 40);
      refresh();
    }
    for (final b in bots) {
      _think(b, dt);
      _move(b, dt, speed * (.84 + .22 * _heat));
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
    while (dots.length < _meals) _food();
    if (dots.length > 800) dots.removeRange(0, dots.length - 800);
    for (final s in all) {
      if (s.dead || s.safe > 0) continue;
      var hit = s.head.distance > world, byMe = false;
      for (final o in all) {
        if (hit) break;
        if (o == s || o.safe > 0) continue;
        final m = (o.r + s.r) * .82;
        for (var i = 0; i < min(o.trail.length, o.pts); i += 2) {
          if ((o.trail[i] - s.head).distanceSquared < m * m) {
            hit = true;
            byMe = o == _me;
            break;
          }
        }
      }
      if (!hit || over) continue;
      _die(s);
      final sp = _view(s.head), wasKing = s == _king;
      if (s == _me) {
        _deadAt = time;
        _lives--;
        fx.burst(sp, _me.color, n: 30, speed: 260);
        fx.shake(16);
        sfx(Sfx.boom);
        buzz(2);
        if (_lives == 0) {
          final sec = _kingTime.round(), cut = _cuts == 0 ? '' : ' and cut off $_cuts';
          after(.7, () => lose(sec > 0 ? 'You were King for $sec seconds$cut' : 'The King is ${_king?.len.round() ?? 0} long. Try again!'));
        }
        refresh();
      } else {
        if (byMe) {
          _cuts++;
          fx.say(wasKing ? 'King down!' : 'Cut off!', sp - const Offset(0, 30), wasKing ? Pal.sun : Colors.white, size: wasKing ? 32 : 24);
          buzz(1);
        }
        if ((Offset.zero & size).contains(sp)) {
          fx.burst(sp, wasKing ? Pal.sun : s.color, stars: wasKing, n: wasKing ? 30 : 18);
          sfx(Sfx.shatter);
        }
      }
    }
    if (bots.any((b) => b.dead)) {
      bots.removeWhere((b) => b.dead);
      refresh();
    }
    // Newcomers, one at a time, and a few more as the run goes on.
    _next -= dt;
    if (bots.length < _crowd && _next <= 0) {
      _next = 1.6;
      _bot();
    }
    _crown();
    if (_king == _me && !over) _kingTime += dt;
    if (_deadAt < 0) _cam = approachO(_cam, _me.head, dt, 7);
    // The view steps back as the snake grows.
    _zoom = approach(_zoom, 1 - .36 * (1 - exp(-max(0, _me.len - 12) / 190)), dt, 2);
    final now = _me.len.round(), king = _king?.len.round() ?? 0;
    if (now != _shown || king != _shownKing) {
      _shown = now;
      _shownKing = king;
      if (now > _top) host.submitBest(_top = now);
      refresh();
    }
  }

  double _next = 0;

  @override
  bool hint() {
    _think(_me..think = 0, 0);
    return true;
  }

  /// Draws [s] in world coordinates; [view] is the part of the world in sight.
  void _drawSnake(Canvas c, _Snake s, Rect view) {
    final n = min(s.trail.length, s.pts);
    final blink = s.safe > 0 && (time * 8).floor().isEven;
    final pa = fill(alpha(s.color, blink ? .5 : 1)), pb = fill(alpha(s.color2, blink ? .5 : 1)), edge = fill(alpha(shade(s.color, -.35), blink ? .3 : 1));
    for (var i = n - 1; i >= 0; i -= 2) {
      final p = s.trail[i];
      if (view.contains(p)) c.drawCircle(p, (s.r + 1.8) * (i > n - 10 ? .55 + .45 * (n - i) / 10 : 1), edge);
    }
    for (var i = n - 1; i >= 0; i--) {
      final p = s.trail[i];
      if (view.contains(p)) c.drawCircle(p, s.r * (i > n - 10 ? .55 + .45 * (n - i) / 10 : 1), (i ~/ 5).isEven ? pa : pb);
    }
    final h = s.head;
    if (!view.contains(h)) return;
    final king = s == _king;
    if (king) c.drawCircle(h, s.r * (2 + .12 * sin(time * 4)), fill(alpha(Pal.sun, .22)));
    c.drawCircle(h, s.r * 1.12, pa);
    for (final k in [-1, 1]) {
      final e = h + Offset.fromDirection(s.dir + k * .75, s.r * .68);
      c.drawCircle(e, s.r * .42, fill(Colors.white));
      c.drawCircle(e + Offset.fromDirection(s.dir, s.r * .14), s.r * .22, fill(Pal.ink));
    }
    if (king) _drawCrown(c, h - Offset(0, s.r * (1.55 + .06 * sin(time * 4))), s.r * 1.05);
  }

  /// A crown centred on [p]; [w] is half its width.
  void _drawCrown(Canvas c, Offset p, double w) {
    final path = polygon([
      p + Offset(-w * .82, w * .6), p + Offset(-w, -w * .42), p + Offset(-w * .46, w * .02), p + Offset(0, -w * .72), //
      p + Offset(w * .46, w * .02), p + Offset(w, -w * .42), p + Offset(w * .82, w * .6),
    ]);
    c.drawPath(path, stroke(const Color(0xFF5A3208), w * .34)..strokeJoin = StrokeJoin.round);
    c.drawPath(path, fill(const Color(0xFFFFC72E)));
    for (final (x, y) in const [(-1.0, -.42), (0.0, -.72), (1.0, -.42)]) c.drawCircle(p + Offset(x * w, y * w), w * .17, fill(const Color(0xFFFFE27A)));
    c.drawCircle(p + Offset(0, w * .28), w * .16, fill(const Color(0xFFF0355A)));
  }

  /// The world fills the whole screen, also behind the header and the button.
  @override
  void paintWorld(Canvas c, Rect screen) {
    final z = _zoom * (.4 + .6 * easeOut(time / .9));
    c.save();
    c.clipRect(screen);
    c.drawRect(screen, fill(const Color(0xFF3A1D33)));
    c.translate(mid.dx, mid.dy);
    c.scale(z);
    c.translate(-_cam.dx, -_cam.dy);
    // From here on in world coordinates.
    final seen = Rect.fromLTRB((screen.left - mid.dx) / z, (screen.top - mid.dy) / z, (screen.right - mid.dx) / z, (screen.bottom - mid.dy) / z).shift(_cam);
    c.drawCircle(Offset.zero, world, fill(const Color(0xFF1B2C4A)));
    final hex = fill(const Color(0xFF223658));
    const st = 58.0;
    for (var y = (seen.top / st).floor(); y <= seen.bottom / st + 1; y++) {
      for (var x = (seen.left / st).floor() - 1; x <= seen.right / st + 1; x++) {
        final p = Offset((x + (y.isOdd ? .5 : 0)) * st, y * st);
        if (p.distance < world - 24) c.drawCircle(p, 23, hex);
      }
    }
    c.drawCircle(Offset.zero, world, stroke(Pal.coral, 7));
    final near = seen.inflate(20);
    for (final (i, d) in dots.indexed) {
      if (!near.contains(d.p)) continue;
      final r = 3.4 + d.v * 1.1 + sin(time * 5 + i) * .7;
      c.drawCircle(d.p, r * 2, fill(alpha(d.c, .22)));
      c.drawCircle(d.p, r, fill(shade(d.c, .25)));
    }
    final view = seen.inflate(50);
    for (final b in bots) if (b != _king) _drawSnake(c, b, view);
    if (_king != _me && _king != null && !_king!.dead) _drawSnake(c, _king!, view);
    if (_deadAt < 0) _drawSnake(c, _me, view);
    c.restore();
  }

  @override
  void paint(Canvas c) {
    // Radar. The King shows as a crown.
    final r = Offset(size.width - 48, 44);
    c.drawCircle(r, 36, fill(alpha(Colors.black, .4)));
    c.drawCircle(r, 36, stroke(alpha(Colors.white, .35), 1.5));
    for (final b in bots) if (b != _king) c.drawCircle(r + b.head / world * 33, 2.2, fill(b.color));
    if (_deadAt < 0) c.drawCircle(r + _me.head / world * 33, 3.6, fill(Colors.white));
    if (_king != null) _drawCrown(c, r + _king!.head / world * 33 - Offset(0, _king == _me ? 7 : 0), 5.5);
  }
}

void _thumb(Canvas c, Size s) {
  final w = s.width;
  void snake(List<Offset> k, double r, Color a, Color b, double dir, {double from = 0, double to = 1}) {
    final p = Path()..moveTo(k[0].dx * w, k[0].dy * w);
    p.cubicTo(k[1].dx * w, k[1].dy * w, k[2].dx * w, k[2].dy * w, k[3].dx * w, k[3].dy * w);
    final m = p.computeMetrics().first;
    for (var d = 0.0; d <= m.length * to; d += r * .35) {
      if (d < m.length * from) continue;
      c.drawCircle(m.getTangentForOffset(d)!.position, r, fill((d / (r * 1.7)).floor().isEven ? a : b));
    }
    if (to < 1) return;
    final h = k[3] * w;
    c.drawCircle(h, r * 1.12, fill(a));
    for (final q in [-1, 1]) {
      final e = h + Offset.fromDirection(dir + q * .75, r * .65);
      c.drawCircle(e, r * .42, fill(Colors.white));
      c.drawCircle(e + Offset.fromDirection(dir, r * .15), r * .22, fill(Pal.ink));
    }
  }

  // On the menu his head looks out of the card.
  final sun = [const Offset(-.05, .45), const Offset(.35, .35), const Offset(.1, .95), artSplit ? const Offset(.945, .74) : const Offset(.62, .76)];
  if (artLayer == Art.front) return snake(sun, w * .1, Pal.sun, Pal.orange, -.3, from: .5);
  for (final (x, y, col) in [(.2, .2, Pal.pink), (.82, .72, Pal.sun), (.5, .1, Pal.mint), (.15, .85, Pal.sky)]) {
    c.drawCircle(Offset(x * w, y * w), w * .05, fill(alpha(col, .3)));
    c.drawCircle(Offset(x * w, y * w), w * .025, fill(col));
  }
  snake(const [Offset(1.1, .1), Offset(.6, .15), Offset(.95, .5), Offset(.68, .42)], w * .08, Pal.sky, shade(Pal.sky, .4), 2.6);
  snake(sun, w * .1, Pal.sun, Pal.orange, -.3, to: artSplit ? .55 : 1);
}
