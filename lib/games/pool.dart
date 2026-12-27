import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import 'discs.dart';
import 'versus.dart';

const poolDef = GameDef(
  id: 'pool',
  title: 'Pool',
  color: Color(0xFF1B8A5A),
  card: Color(0xFF017439),
  ink: Color(0xFFFEE7BB),
  goal: 'Clear your balls, then sink the black one',
  howTo: [
    'Pull back anywhere on the table to aim, like a slingshot. Let go to shoot.',
    'You play red. Pot a red ball and you go again.',
    'Sink the black ball last. Potting it too early loses, and potting the white ball ends your turn.',
  ],
  create: PoolGame.new,
  thumb: _thumb,
  twoPlayers: true,
);

const _h = 1.82, _r = .034, _pr = .062;
const _pockets = [Offset(-.008, -.008), Offset(1.008, -.008), Offset(-.022, _h / 2), Offset(1.022, _h / 2), Offset(-.008, _h + .008), Offset(1.008, _h + .008)];

class PoolGame extends MiniGame with Versus {
  late DiscWorld w;
  late Disc cue;
  late Rect tb;
  late double u;
  Offset? _from;
  Offset _pull = Offset.zero;
  bool _rolling = false, _foul = false, _again = false;
  int _loser = 0;
  final _drops = <(Offset, int, double)>[];
  Offset? _botDir;
  double _botAt = 0;

  @override
  Color get bg => const Color(0xFF15503A);
  @override
  int scoreOf(int side) => _total - _left(side);
  late int _total;
  int _left(int side) => w.discs.where((d) => !d.out && d.kind == side).length;

  @override
  void start() {
    _total = twoPlayers ? 7 : spec.lerpInt(3, 7);
    final kinds = [for (var i = 0; i < _total; i++) ...[1, 2]]..shuffle(rng);
    final spots = <Offset>[];
    for (var row = 0; spots.length < kinds.length + 1; row++) {
      for (var i = 0; i <= row; i++) spots.add(Offset(.5 + (i - row / 2) * _r * 2.06, _h * .3 - row * _r * 1.8));
    }
    kinds.insert(min(4, kinds.length), 3); // Black sits in the middle.
    final d = [for (final (i, k) in kinds.indexed) Disc(spots[i], _r, k)];
    final rnd = Random(3);
    for (final x in d) {
      final a = rnd.nextDouble() * 6, z = rnd.nextDouble() * 2 - 1, q = sqrt(1 - z * z);
      x
        ..sx = cos(a) * q
        ..sy = sin(a) * q
        ..sz = z;
    }
    cue = Disc(const Offset(.5, _h * .76), _r, 0);
    w = DiscWorld([cue, ...d], friction: .34, bounce: .95, walls: (d) => _wall(d, true), onHit: (a, b, s) {
      if (s > .05) sfx(Sfx.hit, volume: min(1, s * .5));
    });
  }

  double _wall(Disc d, bool loud) {
    for (final q in _pockets) {
      final l = (d.p - q).distance;
      if (l < _pr * .92) {
        d.out = true;
        d.v = Offset.zero;
        if (loud) _potted(d, q);
        return 0;
      }
      if (l < _pr * 1.28) return 0;
    }
    var hit = 0.0;
    var x = d.p.dx, y = d.p.dy, vx = d.v.dx, vy = d.v.dy;
    if (x < _r || x > 1 - _r) {
      x = x.clamp(_r, 1 - _r);
      hit = vx.abs();
      vx = (x < .5 ? 1 : -1) * vx.abs() * .8;
    }
    if (y < _r || y > _h - _r) {
      y = y.clamp(_r, _h - _r);
      hit = max(hit, vy.abs());
      vy = (y < .5 ? 1 : -1) * vy.abs() * .8;
    }
    if (hit > 0) {
      d.p = Offset(x, y);
      d.v = Offset(vx, vy);
      if (loud && hit > .15) sfx(Sfx.bounce, volume: min(.6, hit * .3));
    }
    return hit;
  }

  void _potted(Disc d, Offset q) {
    _drops.add((q, d.kind, time));
    sfx(Sfx.pocket);
    buzz(1);
    final p = _px(q);
    if (d.kind == 0) {
      _foul = true;
      fx.say('White ball!', p, Colors.white, size: 22);
    } else if (d.kind == 3) {
      final done = _left(turn) == 0 && !_foul;
      _loser = done ? 3 - turn : turn;
    } else {
      if (d.kind == turn) _again = true;
      fx.burst(p, d.kind == 1 ? p1Color : p2Color, stars: true);
    }
    refresh();
  }

  @override
  void layout() {
    final h = size.height - 50, ww = min(size.width - 44, (h - 44) / _h);
    u = ww;
    tb = Rect.fromCenter(center: Offset(size.width / 2, 44 + h / 2), width: ww, height: ww * _h);
  }

  Offset _px(Offset p) => tb.topLeft + p * u;

  @override
  List<Chip2> chips() => versusChips([Chip2('To pot', '${_left(turn) == 0 ? 'Black' : _left(turn)}')]);

  @override
  bool get canTouch => super.canTouch && !_rolling;

  @override
  void onDown(Offset p) {
    if (!canTouch) return;
    _from = p;
    _pull = Offset.zero;
  }

  @override
  void onMove(Offset p) {
    if (_from == null) return;
    var d = p - _from!;
    final m = u * .55;
    if (d.distance > m) d = d / d.distance * m;
    _pull = d;
  }

  @override
  void onUp(Offset p) {
    if (_from == null) return;
    _from = null;
    final k = _pull.distance / (u * .55);
    if (k > .08) _shoot(-_pull / _pull.distance, k);
    _pull = Offset.zero;
  }

  void _shoot(Offset dir, double power) {
    cue.v = dir * (.35 + 2.75 * power);
    _rolling = true;
    _foul = _again = false;
    sfx(Sfx.hit);
    sfx(Sfx.kick, volume: power * .6);
    buzz(1);
    wake(3);
  }

  void _stopped() {
    _rolling = false;
    if (_loser > 0) {
      if (_foul) _loser = turn; // White and black together always loses.
      final me = _loser == 2;
      after(.5, () => finishMatch(me ? 1 : 0, me ? 0 : 1, stars: _left(2) >= _total * .6 ? 3 : (_left(2) > 1 ? 2 : 1), note: me ? 'Black ball down' : (_left(1) > 0 && turn == 1 ? 'The black ball went in too early' : 'The bot sank the black ball')));
      return;
    }
    if (_foul) {
      cue
        ..out = false
        ..v = Offset.zero;
      var y = _h * .76;
      cue.p = Offset(.5, y);
      while (w.discs.any((d) => d != cue && !d.out && (d.p - cue.p).distance < _r * 2.1)) {
        y += .02;
        cue.p = Offset(.5 + sin(y * 40) * .15, y > _h - .1 ? y = _h * .6 : y);
      }
    }
    passTo(_again && !_foul ? turn : 3 - turn, wait: .5);
  }

  /// Finds a shot for the side to move: pocket, ghost ball and a clear path.
  (Offset, double) _think(double skill) {
    final kind = _left(turn) == 0 ? 3 : turn;
    final own = w.discs.where((d) => !d.out && d.kind == kind).toList();
    bool clear(Offset a, Offset b, List<Disc> skip) {
      final d = b - a, l = d.distance;
      for (final o in w.discs) {
        if (o.out || skip.contains(o)) continue;
        final t = ((o.p - a).dx * d.dx + (o.p - a).dy * d.dy) / (l * l);
        if (t < 0 || t > 1) continue;
        if ((a + d * t - o.p).distance < _r * 1.96) return false;
      }
      return true;
    }

    Offset? dir;
    var best = -1e9, pw = .5;
    for (final o in own) {
      for (final (i, q0) in _pockets.indexed) {
        final q = Offset.lerp(q0, const Offset(.5, _h / 2), .03)!;
        final to = q - o.p, ghost = o.p - to / to.distance * (_r * 2);
        if (ghost.dx < _r * .8 || ghost.dx > 1 - _r * .8 || ghost.dy < _r * .8 || ghost.dy > _h - _r * .8) continue;
        final aim = ghost - cue.p;
        if (aim.distance < .01) continue;
        final cut = (aim.dx * to.dx + aim.dy * to.dy) / (aim.distance * to.distance);
        if (cut < .25 || !clear(cue.p, ghost, [cue, o]) || !clear(o.p, q, [cue, o])) continue;
        // Side pockets only take balls that come in straight.
        if ((i == 2 || i == 3) && to.dy.abs() > to.dx.abs() * 1.1) continue;
        final s = cut * 2 - to.distance - aim.distance * .4;
        if (s > best) {
          best = s;
          dir = aim / aim.distance;
          pw = ((aim.distance * .28 + to.distance * .42) / cut + .1).clamp(.2, .95);
        }
      }
    }
    if (dir == null) {
      own.sort((a, b) => (a.p - cue.p).distance.compareTo((b.p - cue.p).distance));
      final t = own.where((o) => clear(cue.p, o.p, [cue, o])).firstOrNull ?? own.first, d = t.p - cue.p;
      dir = d / d.distance;
      pw = .55;
    }
    final e = (rng.nextDouble() + rng.nextDouble() - 1) * (1 - skill) * .13;
    return (Offset.fromDirection(dir.direction + e), pw);
  }

  @override
  void botMove() {
    busy = true;
    final (d, p) = _think(.12 + spec.t * .85);
    _botDir = d;
    _botAt = time;
    after(.85, () {
      _botDir = null;
      busy = false;
      _shoot(d, p);
    });
  }

  @override
  bool hint() {
    if (!canTouch) return false;
    final (d, p) = _think(1);
    _shoot(d, p);
    return true;
  }

  @override
  List<Tool> tools() => [hintTool(label: 'Best shot')];

  @override
  void update(double dt) {
    if (!_rolling) return;
    w.advance(dt);
    wake(.6);
    if (w.still && !over) _stopped();
  }

  @override
  void paint(Canvas c) {
    banner(c, Offset(size.width / 2, max(20, tb.top - 42)));
    final k = appear(0, dur: .5);
    if (k <= 0) return;
    c.save();
    c.translate(size.width / 2, tb.center.dy);
    c.scale(k);
    c.translate(-size.width / 2, -tb.center.dy);
    rr(c, tb.inflate(21).translate(0, 6), 28, alpha(Pal.ink, .4));
    rr(c, tb.inflate(21), 28, const Color(0xFF6B3F22));
    rr(c, tb.inflate(18), 25, const Color(0xFF9A5F36));
    rr(c, tb.inflate(8), 14, const Color(0xFF0E6B43));
    c.drawRect(tb, fill(const Color(0xFF1FA268)));
    c.drawRect(
        tb,
        Paint()
          ..shader = RadialGradient(radius: .9, colors: [alpha(Colors.white, .13), alpha(Pal.ink, .1)]).createShader(tb));
    c.drawLine(_px(const Offset(0, _h * .76)), _px(const Offset(1, _h * .76)), stroke(alpha(Colors.white, .16), 2));
    for (final q in _pockets) {
      c.drawCircle(_px(q), _pr * u * 1.12, fill(const Color(0xFF6B3F22)));
      c.drawCircle(_px(q), _pr * u, fill(const Color(0xFF12131F)));
    }
    c.restore();
    for (final (q, kind, t) in _drops) {
      final a = (time - t) / .3;
      if (a < 1) _ballAt(c, _px(q), _r * u * (1 - a), kind, null);
    }
    _drops.removeWhere((d) => time - d.$3 > .4);
    final aiming = _pull.distance > u * .045;
    final dir = _botDir ?? (aiming ? -_pull / _pull.distance : null);
    if (dir != null && !cue.out) _guide(c, dir);
    for (final (i, d) in w.discs.indexed) {
      if (d.out) continue;
      final e = appear(i + 6, step: .035);
      if (e > 0) _ballAt(c, _px(d.p), _r * u * e, d.kind, d);
    }
    if (dir != null && !cue.out) {
      final pull = _botDir != null ? .25 + .15 * sin((time - _botAt) * 5) : _pull.distance / (u * .55);
      _stick(c, _px(cue.p) - dir * (_r * u * 1.5 + pull * u * .2), dir);
      if (_botDir == null) {
        final b = Rect.fromLTWH(tb.right + 26 > size.width - 6 ? size.width - 14 : tb.right + 26, tb.center.dy - 70, 8, 140);
        rr(c, b, 4, alpha(Colors.black, .4));
        rr(c, Rect.fromLTRB(b.left, b.bottom - 140 * pull, b.right, b.bottom), 4, Color.lerp(Pal.mint, Pal.red, pull)!);
      }
    }
  }

  /// Shows where the white ball goes and how the first ball will leave.
  void _guide(Canvas c, Offset dir) {
    var t = 9.0;
    Disc? hit;
    for (final o in w.discs) {
      if (o.out || o == cue) continue;
      final d = o.p - cue.p, along = d.dx * dir.dx + d.dy * dir.dy, off2 = d.distanceSquared - along * along, m = 4 * _r * _r;
      if (along <= 0 || off2 >= m) continue;
      final q = along - sqrt(m - off2);
      if (q < t) {
        t = q;
        hit = o;
      }
    }
    for (final (v, d, lo, hi) in [(cue.p.dx, dir.dx, _r, 1 - _r), (cue.p.dy, dir.dy, _r, _h - _r)]) {
      if (d.abs() < 1e-6) continue;
      final q = ((d > 0 ? hi : lo) - v) / d;
      if (q < t) {
        t = q;
        hit = null;
      }
    }
    final a = _px(cue.p), b = _px(cue.p + dir * t);
    final len = (b - a).distance;
    for (var s = _r * u * 1.6; s < len; s += 13) c.drawCircle(a + dir * s, 1.9, fill(alpha(Colors.white, .8)));
    c.drawCircle(b, _r * u, stroke(alpha(Colors.white, .8), 1.8));
    if (hit != null) {
      final n = hit.p - (cue.p + dir * t), m = n / n.distance;
      // Longer help line on the gentle levels.
      c.drawLine(_px(hit.p), _px(hit.p + m * (.34 - spec.t * .26)), stroke(alpha(Colors.white, .75), 2.4));
    }
  }

  void _stick(Canvas c, Offset tip, Offset dir) {
    final l = u * .85, n = Offset(-dir.dy, dir.dx);
    final end = tip - dir * l;
    c.drawLine(tip + const Offset(4, 7), end + const Offset(6, 11), stroke(alpha(Pal.ink, .25), 7));
    c.drawPath(polygon([tip + n * 2.6, tip - n * 2.6, end - n * 5.5, end + n * 5.5]), fill(const Color(0xFFE9C08A)));
    c.drawPath(polygon([tip - dir * (l * .62) + n * 4.4, tip - dir * (l * .62) - n * 4.4, end - n * 5.5, end + n * 5.5]), fill(const Color(0xFF4B2A1A)));
    c.drawLine(tip, tip - dir * 7, stroke(Pal.sky, 5));
  }
}

void _ballAt(Canvas c, Offset p, double r, int kind, Disc? d) {
  if (r <= 0) return;
  final col = const [Color(0xFFF7F3E6), p1Color, p2Color, Color(0xFF23232E)][kind];
  if (!flatArt) c.drawCircle(p + Offset(r * .25, r * .4), r, fill(alpha(Pal.ink, .32)));
  c.drawCircle(p, r, fill(col));
  if (d != null && kind != 0) {
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: p, radius: r)));
    for (final s in [1.0, -1.0]) {
      if (d.sz * s < -.1) continue;
      final q = p + Offset(d.sx * s, d.sy * s) * r * .8;
      final squash = .35 + .65 * clamp01(d.sz * s);
      c.save();
      c.translate(q.dx, q.dy);
      c.rotate(atan2(d.sy * s, d.sx * s));
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: r * .95 * squash, height: r * .95), fill(Colors.white));
      if (kind == 3 && squash > .7) text(c, '8', Offset.zero, r * .72, Pal.ink);
      c.restore();
    }
    c.restore();
  }
  if (flatArt) return;
  c.drawCircle(
      p,
      r,
      Paint()
        ..shader = RadialGradient(center: const Alignment(-.4, -.5), radius: 1.1, colors: [alpha(Colors.white, .5), alpha(Colors.white, 0), alpha(Pal.ink, .4)], stops: const [0, .4, 1])
            .createShader(Rect.fromCircle(center: p, radius: r)));
}

void _thumb(Canvas c, Size s) {
  final r = s.width * .088;
  var i = 0;
  const k = [1, 2, 1, 2, 3, 2, 1, 2, 1, 1];
  for (var row = 0; row < 4; row++) {
    for (var x = 0; x <= row; x++) {
      final d = Disc(Offset.zero, 1, 1)
        ..sx = sin(i * 2.3) * .6
        ..sy = cos(i * 1.7) * .6
        ..sz = .5;
      if (k[i] == 3) d..sx = 0..sy = 0..sz = 1;
      _ballAt(c, Offset(s.width / 2 + (x - row / 2) * r * 2.04, s.height * .64 - row * r * 1.78), r, k[i++], d);
    }
  }
  _ballAt(c, Offset(s.width * .5, s.height * .87), r, 0, null);
  c.drawLine(Offset(s.width * .3, s.height * .84), Offset(s.width * .1, s.height * 1.3), stroke(const Color(0xFFE9C08A), r * .5));
}
