import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import 'discs.dart';
import 'versus.dart';

const soccerDef = GameDef(
  id: 'soccer',
  title: 'Flick Soccer',
  color: Color(0xFF45A845),
  card: Color(0xFF62AED2),
  ink: Color(0xFFFFFFFF),
  goal: 'Flick your players and score',
  howTo: [
    'Pull back one of your red players and let go to flick it.',
    'Knock the ball into the upper goal. You and the bot take turns.',
    'Score the needed number of goals first to win the match.',
  ],
  create: SoccerGame.new,
  thumb: _thumb,
  twoPlayers: true,
);

const _fh = 1.5, _pr = .052, _br = .03, _gw = .19; // half goal width

class SoccerGame extends MiniGame with Versus {
  late DiscWorld w;
  late Disc ball;
  late Rect f;
  late double u;
  int _a = 0, _b = 0, _need = 1, _shots = 0;
  Disc? _sel;
  Offset _pull = Offset.zero, _from = Offset.zero;
  bool _rolling = false, _scored = false;
  double _kickAt = 0, _goalAt = -9;

  @override
  Color get bg => const Color(0xFF3F8FC4);
  @override
  int scoreOf(int side) => side == 1 ? _a : _b;

  @override
  void start() {
    _need = twoPlayers ? 2 : (spec.t < .15 ? 1 : (spec.t < .6 ? 2 : 3));
    _place();
  }

  void _place() {
    const f1 = [Offset(.5, 1.4), Offset(.25, 1.18), Offset(.75, 1.18), Offset(.38, .95), Offset(.62, .95)];
    final n2 = twoPlayers ? 5 : spec.lerpInt(3, 5);
    ball = Disc(const Offset(.5, _fh / 2), _br, 0, mass: .42);
    w = DiscWorld([
      ball,
      for (final p in f1) Disc(p, _pr, 1),
      for (final p in f1.take(n2)) Disc(Offset(1 - p.dx, _fh - p.dy), _pr, 2),
    ], friction: .5, bounce: .82, walls: (d) => _wall(d, true), onHit: (a, b, s) {
      if (s < .06) return;
      if (a.kind == 0 || b.kind == 0) {
        sfx(Sfx.kick, volume: min(1, s * .8));
      } else {
        sfx(Sfx.hit, volume: min(.8, s * .5));
      }
    });
    _kickAt = time;
    _scored = false;
  }

  double _wall(Disc d, bool loud) {
    var x = d.p.dx, y = d.p.dy, vx = d.v.dx, vy = d.v.dy, hit = 0.0;
    final r = d.r;
    if (d.kind == 0 && (x - .5).abs() < _gw - r * .4 && (y < r || y > _fh - r)) {
      // Inside the goal mouth: let it run into the net.
      if (y < -r * 1.1 || y > _fh + r * 1.1) {
        if (loud && !_scored) _goal(y < 0 ? 1 : 2);
        d.v = d.v * .9;
        d.p = Offset(x, y.clamp(-.075, _fh + .075));
      }
      return 0;
    }
    if (x < r || x > 1 - r) {
      x = x.clamp(r, 1 - r);
      hit = vx.abs();
      vx = (x < .5 ? 1 : -1) * vx.abs() * .75;
    }
    if (y < r || y > _fh - r) {
      y = y.clamp(r, _fh - r);
      hit = max(hit, vy.abs());
      vy = (y < .5 ? 1 : -1) * vy.abs() * .75;
    }
    if (hit > 0) {
      d.p = Offset(x, y);
      d.v = Offset(vx, vy);
      if (loud && hit > .15) sfx(Sfx.bounce, volume: min(.6, hit * .4));
    }
    return hit;
  }

  void _goal(int side) {
    _scored = true;
    _goalAt = time;
    side == 1 ? _a++ : _b++;
    fx.say('GOAL!', mid, side == 1 ? Pal.sun : Colors.white, size: 58);
    fx.burst(_px(Offset(.5, side == 1 ? 0 : _fh)), side == 1 ? p1Color : p2Color, stars: true, n: 30, speed: 280);
    fx.shake(12);
    sfx(side == 1 || twoPlayers ? Sfx.goal : Sfx.lose);
    buzz(2);
    refresh();
    after(1.9, () {
      _rolling = false;
      if (_a >= _need || _b >= _need) {
        finishMatch(_a, _b, stars: _b == 0 ? (_shots <= _need * 5 ? 3 : 2) : 1);
      } else {
        _place();
        sfx(Sfx.start, volume: .7);
        passTo(3 - side, wait: 1.1);
      }
    });
  }

  @override
  void layout() {
    final h = size.height - 44;
    u = min(size.width - 40, (h - 78) / _fh);
    f = Rect.fromCenter(center: Offset(size.width / 2, 42 + h / 2), width: u, height: u * _fh);
  }

  Offset _px(Offset p) => f.topLeft + p * u;

  @override
  List<Chip2> chips() => versusChips([Chip2('Goals', '$_need')]);

  @override
  bool get canTouch => super.canTouch && !_rolling;

  @override
  void onDown(Offset p) {
    if (!canTouch) return;
    var bd = u * .11;
    for (final d in w.discs) {
      if (d.kind != turn) continue;
      final l = (_px(d.p) - p).distance;
      if (l < bd) {
        bd = l;
        _sel = d;
      }
    }
    if (_sel == null) return;
    _from = p;
    _pull = Offset.zero;
    sfx(Sfx.select);
    buzz();
  }

  @override
  void onMove(Offset p) {
    if (_sel == null) return;
    var d = p - _from;
    final m = u * .4;
    if (d.distance > m) d = d / d.distance * m;
    _pull = d;
  }

  @override
  void onUp(Offset p) {
    final s = _sel;
    _sel = null;
    if (s == null) return;
    final k = _pull.distance / (u * .4);
    if (k > .1) _flick(s, -_pull / _pull.distance, k);
    _pull = Offset.zero;
  }

  void _flick(Disc d, Offset dir, double k) {
    d.v = dir * (.25 + 2.05 * k);
    _rolling = true;
    if (turn == 1) _shots++;
    sfx(Sfx.whoosh, volume: .6);
    buzz(1);
    wake(3);
  }

  /// Tries flicks in a fast copy of the world and keeps the best one.
  (Disc, Offset, double) _think(double skill, int tries) {
    final own = w.discs.where((d) => d.kind == turn).toList(), up = turn == 1 ? -1.0 : 1.0;
    final goal = Offset(.5, turn == 1 ? -.04 : _fh + .04);
    var best = -1e9;
    late (Disc, Offset, double) pick;
    for (var i = 0; i < tries; i++) {
      final d = own[i % own.length];
      // Aim so that the ball leaves towards the goal, plus some variety.
      final target = goal + Offset((rng.nextDouble() - .5) * _gw * 1.4, 0);
      final to = target - ball.p, contact = ball.p - to / to.distance * (_br + _pr) * .9;
      var a = (i < own.length * 3 ? contact - d.p : ball.p - d.p).direction;
      a += (rng.nextDouble() - .5) * (i < own.length ? .02 : .3);
      final k = i < own.length * 2 ? .95 : .35 + rng.nextDouble() * .65;
      final dir = Offset.fromDirection(a);
      final copy = [for (final x in w.discs) x.copy()];
      late DiscWorld sim;
      sim = DiscWorld(copy, friction: w.friction, bounce: w.bounce, walls: (x) => _wall(x, false));
      copy[w.discs.indexOf(d)].v = dir * (.25 + 2.05 * k);
      var s = 0.0;
      for (var n = 0; n < 340; n++) {
        sim.step(1 / 130);
        final y = copy[0].p.dy;
        if (y < -_br || y > _fh + _br) {
          s = ((y < 0) == (turn == 1) ? 100 : -200) - n * .02;
          break;
        }
        if (sim.still) break;
      }
      final q = copy[0].p;
      s += (q.dy - _fh / 2) * up * 6 - (q.dx - .5).abs() * 2 + (q == ball.p ? -4 : 0);
      if (s > best) {
        best = s;
        pick = (d, dir, k);
      }
    }
    final e = (rng.nextDouble() + rng.nextDouble() - 1) * (1 - skill) * .3;
    return (pick.$1, Offset.fromDirection(pick.$2.direction + e), pick.$3);
  }

  @override
  void botMove() {
    final (d, dir, k) = _think(.1 + spec.t * .9, spec.lerpInt(6, 60));
    busy = true;
    _sel = d;
    _pull = Offset.zero;
    _botPull = -dir * (k * u * .4);
    after(.6, () {
      _sel = null;
      _botPull = null;
      busy = false;
      _flick(d, dir, k);
    });
  }

  Offset? _botPull;

  @override
  bool hint() {
    if (!canTouch) return false;
    final (d, dir, k) = _think(1, 70);
    _flick(d, dir, k);
    return true;
  }

  @override
  List<Tool> tools() => [hintTool(label: 'Best kick')];

  @override
  void update(double dt) {
    if (_botPull != null) _pull = approachO(_pull, _botPull!, dt, 7);
    if (!_rolling) return;
    w.advance(dt);
    wake(.6);
    if (w.still && !_scored && !over) {
      _rolling = false;
      passTo(3 - turn, wait: .4);
    }
  }

  @override
  void paint(Canvas c) {
    banner(c, Offset(size.width / 2, 20));
    final k = appear(0, dur: .5);
    if (k <= 0) return;
    c.save();
    c.translate(f.center.dx, f.center.dy);
    c.scale(k);
    c.translate(-f.center.dx, -f.center.dy);
    _field(c, f, time - _goalAt);
    c.restore();
    final s = _sel;
    if (s != null && _pull.distance > u * .03) {
      final p = _px(s.p), d = -_pull / _pull.distance, l = _pull.distance * 1.7, n = Offset(-d.dy, d.dx), t = _pull.distance / (u * .4);
      final col = Color.lerp(Pal.sun, Pal.red, t)!;
      final a = p + d * (_pr * u * 1.2), b = p + d * (_pr * u * 1.2 + l);
      c.drawPath(polygon([a + n * 5, a - n * 5, b - n * 9, b - n * 19, b + d * 24, b + n * 19, b + n * 9]), fill(alpha(col, .85)));
    }
    for (final (i, d) in w.discs.indexed) {
      final e = max(0.0, backOut((time - _kickAt - (_kickAt == 0 ? .35 : 0) - i * .05) / .35));
      if (e <= 0) continue;
      final p = _px(d.p);
      if (d.kind == 0) {
        c.drawCircle(p + const Offset(2, 5), _br * u * e, fill(alpha(Pal.ink, .3)));
        _football(c, p, _br * u * e, d);
      } else {
        final on = canTouch && d.kind == turn;
        _player(c, p, _pr * u * e, d.kind, d.spin, glow: d == s ? 1 : (on ? .35 + .25 * sin(time * 5) : 0));
        if (on) wake(.3);
      }
    }
  }
}

void _field(Canvas c, Rect f, double since) {
  final u = f.width;
  for (final top in [true, false]) {
    final y = top ? f.top : f.bottom, d = top ? -1.0 : 1.0;
    final net = Rect.fromLTRB(f.center.dx - _gw * u, min(y, y + d * u * .1), f.center.dx + _gw * u, max(y, y + d * u * .1));
    rr(c, net.inflate(5), 7, Colors.white);
    final hot = since < 1 && since >= 0 ? sin(since * 20).abs() * .5 : 0.0;
    c.drawRect(net, fill(shade(top ? p2Color : p1Color, hot)));
    final m = stroke(alpha(Colors.white, .45), 1.4);
    for (var i = 1; i < 11; i++) c.drawLine(Offset(net.left + net.width * i / 11, net.top), Offset(net.left + net.width * i / 11, net.bottom), m);
    for (var i = 1; i < 4; i++) c.drawLine(Offset(net.left, net.top + net.height * i / 4), Offset(net.right, net.top + net.height * i / 4), m);
  }
  rr(c, f.inflate(6), 9, Colors.white);
  c.save();
  c.clipRect(f);
  for (var i = 0; i < 10; i++) {
    c.drawRect(Rect.fromLTWH(f.left, f.top + f.height * i / 10, f.width, f.height / 10 + 1), fill(i.isEven ? const Color(0xFF55B948) : const Color(0xFF4AAA3F)));
  }
  final l = stroke(alpha(Colors.white, .9), u * .012);
  c.drawLine(f.centerLeft, f.centerRight, l);
  c.drawCircle(f.center, u * .13, l);
  c.drawCircle(f.center, u * .015, fill(Colors.white));
  for (final y in [f.top, f.bottom]) {
    c.drawCircle(Offset(f.center.dx, y == f.top ? y + u * .17 : y - u * .17), u * .09, l);
    final b = Rect.fromCenter(center: Offset(f.center.dx, y), width: u * .58, height: u * .4);
    c.drawRect(b, fill(const Color(0xFF50B244)));
    c.drawRect(b, l);
  }
  c.restore();
  // Goal line opening.
  for (final y in [f.top - 3, f.bottom + 3]) {
    c.drawLine(Offset(f.center.dx - _gw * u + 3, y), Offset(f.center.dx + _gw * u - 3, y), stroke(const Color(0xFF50B244), 7, cap: StrokeCap.butt));
  }
}

void _player(Canvas c, Offset p, double r, int kind, double spin, {double glow = 0}) {
  final col = kind == 1 ? p1Color : p2Color;
  if (glow > 0) c.drawCircle(p, r * 1.28, fill(alpha(Colors.white, glow * .8)));
  if (!flatArt) c.drawCircle(p + Offset(r * .12, r * .26), r, fill(alpha(Pal.ink, .35)));
  c.drawCircle(p, r, fill(Pal.ink));
  c.drawCircle(p, r * .83, fill(col));
  if (!flatArt) c.drawArc(Rect.fromCircle(center: p, radius: r * .68), -2.6, 1.4, false, stroke(alpha(Colors.white, .45), r * .12));
  c.drawPath(starPath(p, r * .47, rot: -pi / 2 + spin), fill(Colors.white));
}

void _football(Canvas c, Offset p, double r, Disc d) {
  if (r <= 0) return;
  c.drawCircle(p, r, fill(Pal.ink));
  c.drawCircle(p, r * .86, fill(Colors.white));
  c.save();
  c.clipPath(Path()..addOval(Rect.fromCircle(center: p, radius: r * .86)));
  // Dark patches on a rolling sphere, spread around the painted spot.
  final n = [d.sx, d.sy, d.sz];
  final t = n[2].abs() < .9 ? [n[1], -n[0], 0.0] : [0.0, n[2], -n[1]];
  final tl = sqrt(t[0] * t[0] + t[1] * t[1] + t[2] * t[2]);
  final a = [t[0] / tl, t[1] / tl, t[2] / tl];
  final b = [n[1] * a[2] - n[2] * a[1], n[2] * a[0] - n[0] * a[2], n[0] * a[1] - n[1] * a[0]];
  for (final v in [n, [-n[0], -n[1], -n[2]], a, b, [-a[0], -a[1], -a[2]], [-b[0], -b[1], -b[2]]]) {
    if (v[2] < .05) continue;
    c.drawCircle(p + Offset(v[0], v[1]) * r * .8, r * .3 * (.5 + .5 * v[2]), fill(Pal.ink));
  }
  c.restore();
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .54;
  final f = Rect.fromCenter(center: s.center(Offset.zero), width: u, height: u * 1.24);
  c.save();
  c.translate(f.center.dx, f.center.dy);
  c.rotate(.3);
  c.translate(-f.center.dx, -f.center.dy);
  _field(c, f, 9);
  for (final (x, y, k) in [(.5, .12, 2), (.22, .36, 2), (.78, .36, 2), (.3, .82, 1), (.72, .86, 1), (.5, 1.1, 1)]) _player(c, f.topLeft + Offset(x * u, y * u), u * .085, k, 0);
  _football(c, f.topLeft + Offset(.52 * u, .62 * u), u * .06, Disc(Offset.zero, 1, 0));
  c.restore();
}
