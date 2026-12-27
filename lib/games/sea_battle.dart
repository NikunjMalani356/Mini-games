import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const seaDef = GameDef(
  id: 'sea',
  title: 'Sea Battle',
  color: Color(0xFF2B6CB0),
  card: Color(0xFF424965),
  ink: Color(0xFFF59676),
  goal: 'Sink the hidden fleet first',
  howTo: [
    'Drag your ships into place and tap one to turn it, or let Shuffle do it.',
    'Press Start, then tap the upper sea to fire.',
    'A hit gives you another shot. Sink all ships before the bot sinks yours.',
  ],
  create: SeaGame.new,
  thumb: _thumb,
);

class _Ship {
  _Ship(this.len);
  final int len;
  int x = 0, y = 0;
  bool vert = false;
  Offset? drag;
  double sunkAt = -1;
  Iterable<(int, int)> get cells => [for (var i = 0; i < len; i++) vert ? (x, y + i) : (x + i, y)];
}

class _Shot {
  _Shot(this.i, this.mine, this.hit, this.at);
  final int i;
  final bool mine, hit;
  final double at; // moment of impact
}

class SeaGame extends MiniGame {
  static const w = 8, h = 8;
  late List<_Ship> _mine, _foe;
  final _shots = <_Shot>[];
  late Grid gFoe, gMine, gSet;
  bool _setup = true, _my = true, _busy = false;
  _Ship? _drag;
  Offset _off = Offset.zero, _down0 = Offset.zero;
  int _ox = 0, _oy = 0;
  bool _moved = false;
  double _phaseAt = 0;

  @override
  Color get bg => const Color(0xFF1C4E80);
  @override
  bool get realtime => true; // Waves.

  @override
  void start() {
    const fleet = [4, 3, 3, 2, 2];
    _mine = [for (final l in fleet) _Ship(l)];
    _foe = [for (final l in fleet) _Ship(l)];
    _random(_mine);
    _random(_foe);
  }

  void _random(List<_Ship> s) {
    for (final a in s) a.x = -99;
    for (final a in s) {
      var tries = 0;
      do {
        a.vert = rng.nextBool();
        a.x = rng.nextInt(a.vert ? w : w - a.len + 1);
        a.y = rng.nextInt(a.vert ? h - a.len + 1 : h);
      } while (!_ok(a, s) && ++tries < 300);
      if (tries >= 300) return _random(s);
    }
  }

  bool _ok(_Ship a, List<_Ship> all) {
    for (final (x, y) in a.cells) {
      if (x < 0 || y < 0 || x >= w || y >= h) return false;
      for (final b in all) {
        if (b == a) continue;
        for (final (p, q) in b.cells) if ((p - x).abs() < 2 && (q - y).abs() < 2) return false;
      }
    }
    return true;
  }

  @override
  void layout() {
    gSet = Grid.fit(size, w, h, pad: 18, top: 44, bottom: 10);
    final small = min(size.height * .33, size.width * .6);
    gFoe = Grid.fit(size, w, h, pad: 14, bottom: small + 8, top: 26);
    gMine = Grid.fit(Size(size.width, size.height), w, h, pad: 10, top: size.height - small, bottom: 0);
  }

  int _afloat(List<_Ship> s) => s.where((a) => a.sunkAt < 0).length;

  @override
  bool get versus => true;

  @override
  List<Chip2> chips() => [
        Chip2('You', '${_afloat(_mine)} ships', color: Pal.coral, active: !_setup && _my && !over),
        Chip2('Bot', '${_afloat(_foe)} ships', color: Pal.sky, active: !_setup && !_my && !over),
      ];

  @override
  void onDown(Offset p) {
    if (_setup) {
      final i = gSet.hit(p);
      if (i < 0) return;
      for (final s in _mine) {
        if (!s.cells.contains((i % w, i ~/ w))) continue;
        _drag = s;
        _off = p - gSet.at(s.x, s.y).topLeft;
        _down0 = p;
        _moved = false;
        _ox = s.x;
        _oy = s.y;
        sfx(Sfx.select);
      }
      return;
    }
    final i = gFoe.hit(p);
    if (i < 0 || !_my || _busy || _shots.any((s) => s.mine && s.i == i)) return;
    _fire(i, true);
  }

  @override
  void onMove(Offset p) {
    final s = _drag;
    if (s == null) return;
    if ((p - _down0).distance > 10) _moved = true;
    if (!_moved) return;
    s.drag = p - _off;
    s.x = ((s.drag!.dx - gSet.origin.dx) / gSet.cell).round().clamp(0, s.vert ? w - 1 : w - s.len);
    s.y = ((s.drag!.dy - gSet.origin.dy) / gSet.cell).round().clamp(0, s.vert ? h - s.len : h - 1);
  }

  @override
  void onUp(Offset p) {
    final s = _drag;
    _drag = null;
    if (s == null) return;
    s.drag = null;
    if (!_moved) {
      s.vert = !s.vert;
      s.x = s.x.clamp(0, s.vert ? w - 1 : w - s.len);
      s.y = s.y.clamp(0, s.vert ? h - s.len : h - 1);
      if (!_ok(s, _mine)) {
        s.vert = !s.vert;
        s.x = _ox;
        s.y = _oy;
        sfx(Sfx.wrong);
        fx.shake(5);
        return;
      }
    } else if (!_ok(s, _mine)) {
      s.x = _ox;
      s.y = _oy;
      sfx(Sfx.wrong, volume: .6);
      return;
    }
    sfx(Sfx.place);
    buzz();
  }

  void _fire(int i, bool me) {
    _busy = true;
    final fleet = me ? _foe : _mine;
    final ship = fleet.where((s) => s.cells.contains((i % w, i ~/ w))).firstOrNull;
    final hit = time + .45;
    _shots.add(_Shot(i, me, ship != null, hit));
    sfx(Sfx.whoosh, volume: .7);
    after(.45, () {
      final p = (me ? gFoe : gMine).ofIndex(i).center;
      if (ship == null) {
        sfx(Sfx.splash);
        fx.burst(p, Colors.white, n: 12, speed: 120);
      } else {
        sfx(Sfx.boom);
        buzz(me ? 1 : 2);
        fx.burst(p, Pal.orange, n: 18, speed: 200);
        fx.shake(me ? 8 : 12);
        if (ship.cells.every((c) => _shots.any((s) => s.mine == me && s.i == c.$2 * w + c.$1))) {
          ship.sunkAt = time;
          sfx(me ? Sfx.combo : Sfx.undo);
          fx.say(me ? 'Ship sunk!' : 'They sank a ship', p, me ? Pal.sun : Colors.white);
        }
      }
      refresh();
      if (_afloat(fleet) == 0) {
        final left = _afloat(_mine);
        after(.8, () => me ? win(stars: left >= 3 ? 3 : (left == 2 ? 2 : 1), note: '$left of your ships survived') : lose('Your fleet is gone'));
        return;
      }
      after(.5, () {
        if (ship == null) _my = !me;
        _busy = false;
        refresh();
        if (!_my) {
          _busy = true;
          after(.45, () => _fire(_aim(false, spec.t), false));
        }
      });
    });
  }

  /// Chooses a square from how many hidden ships could still lie there.
  int _aim(bool me, double skill) {
    final fleet = me ? _foe : _mine, my = {for (final s in _shots) if (s.mine == me) s.i: s.hit};
    final sunk = {for (final s in fleet) if (s.sunkAt >= 0) ...s.cells.map((c) => c.$2 * w + c.$1)};
    final open = [for (var i = 0; i < w * h; i++) if (!my.containsKey(i)) i]..shuffle(rng);
    if (rng.nextDouble() > .45 + skill * .6) return open.first;
    final wounded = {for (final e in my.entries) if (e.value && !sunk.contains(e.key)) e.key};
    final heat = <int, double>{};
    for (final s in fleet.where((s) => s.sunkAt < 0)) {
      for (final v in [true, false]) {
        for (var y = 0; y <= (v ? h - s.len : h - 1); y++) {
          for (var x = 0; x <= (v ? w - 1 : w - s.len); x++) {
            final c = [for (var k = 0; k < s.len; k++) v ? (y + k) * w + x : y * w + x + k];
            if (c.any((i) => my[i] == false || sunk.contains(i))) continue;
            // Ships never touch, so squares around a sunk one stay empty.
            if (skill > .5 && c.any((i) => sunk.any((q) => (q % w - i % w).abs() < 2 && (q ~/ w - i ~/ w).abs() < 2))) continue;
            final on = c.where(wounded.contains).length;
            for (final i in c) if (!my.containsKey(i)) heat[i] = (heat[i] ?? 0) + (on > 0 ? 60.0 * on * on : 1);
          }
        }
      }
    }
    var best = open.first, bs = -1.0;
    for (final i in open) {
      final v = (heat[i] ?? 0) + rng.nextDouble() * (3 - skill * 2.8);
      if (v > bs) {
        bs = v;
        best = i;
      }
    }
    return best;
  }

  void _begin() {
    if (!ready || !_setup) return;
    _setup = false;
    _phaseAt = time;
    sfx(Sfx.start);
    refresh();
  }

  @override
  bool hint() {
    if (_setup) {
      _begin();
      return true;
    }
    if (!_my || _busy) return false;
    _fire(_aim(true, 1), true);
    return true;
  }

  @override
  List<Tool> tools() => _setup
      ? [
          Tool(Icons.shuffle_rounded, 'Shuffle', () {
            if (!ready) return;
            _random(_mine);
            sfx(Sfx.whoosh);
          }),
          Tool(Icons.play_arrow_rounded, 'Start', _begin, color: Pal.mint),
        ]
      : [hintTool(label: 'Best shot')];

  void _sea(Canvas c, Grid g, Color a, {double k = 1}) {
    rr(c, g.rect.inflate(6).translate(0, 4), 14, alpha(Pal.ink, .35 * k));
    rr(c, g.rect.inflate(6), 14, alpha(shade(a, -.25), k));
    for (var i = 0; i < w * h; i++) {
      final e = _setup ? appear(i % w + i ~/ w, step: .025) : backOut((time - _phaseAt - (i % w + i ~/ w) * .02) / .35);
      if (e <= 0) continue;
      final wave = sin(time * 1.6 + i % w * .7 + i ~/ w * .9) * .04;
      at(c, g.ofIndex(i).center, e, () => rr(c, Rect.fromCenter(center: Offset.zero, width: g.cell - 2.5, height: g.cell - 2.5), g.cell * .15, shade(a, .08 + wave)));
    }
  }

  void _marks(Canvas c, Grid g, bool me) {
    for (final s in _shots.where((s) => s.mine == me)) {
      final p = g.ofIndex(s.i).center, t = time - s.at;
      if (t < 0) {
        // The shell flies in from the shooter's side.
        final f = 1 + t / .45, from = me ? Offset(size.width / 2, size.height) : Offset(size.width / 2, 0);
        final q = Offset.lerp(from, p, f)! - Offset(0, sin(f * pi) * 70);
        c.drawCircle(q, g.cell * .16 * (1 + sin(f * pi) * .8), fill(Pal.ink));
        continue;
      }
      final k = backOut(t / .25);
      if (s.hit) {
        c.drawPath(starPath(p, g.cell * .42 * k, n: 8, inner: .62, rot: s.i * 1.0), fill(Pal.orange));
        c.drawPath(starPath(p, g.cell * .27 * k, n: 8, inner: .6, rot: s.i * 2.0), fill(Pal.sun));
        cross(c, p, g.cell * .12 * k, Pal.red, g.cell * .08);
      } else {
        c.drawCircle(p, g.cell * .15 * k, fill(alpha(Colors.white, .85)));
        if (t < .8) c.drawCircle(p, g.cell * (.2 + t * .5), stroke(alpha(Colors.white, .8 - t), 2));
      }
    }
  }

  @override
  void paint(Canvas c) {
    if (_setup) {
      final k = appear(0);
      if (k > 0) text(c, 'Place your ships', Offset(size.width / 2, max(20, gSet.rect.top - 30)), 24, Colors.white, scale: k);
      _sea(c, gSet, const Color(0xFF2F7CC0), k: clamp01(time * 3));
      for (final (i, s) in _mine.indexed) {
        final e = appear(i + 5, step: .08);
        if (e <= 0) continue;
        if (s.drag != null) {
          final good = _ok(s, _mine);
          for (final (x, y) in s.cells) rr(c, gSet.at(x, y).deflate(2), 6, alpha(good ? Pal.mint : Pal.red, .55));
        }
        final o = s.drag ?? gSet.at(s.x, s.y).topLeft;
        final bob = s.drag == null ? sin(time * 2 + i) * 1.5 : -6.0;
        final sz = Size((s.vert ? 1 : s.len) * gSet.cell, (s.vert ? s.len : 1) * gSet.cell);
        at(c, o + Offset(sz.width / 2, sz.height / 2 + bob), e, () => _ship(c, gSet.cell, s.len, Pal.coral), angle: s.vert ? pi / 2 : 0);
      }
      return;
    }
    final a = easeOut((time - _phaseAt) / .5);
    text(c, over ? '' : (_my ? 'Your shot' : 'Bot is aiming'), Offset(size.width / 2, max(12, gFoe.rect.top - 20)), 19, alpha(Colors.white, a));
    _sea(c, gFoe, const Color(0xFF2F7CC0), k: a);
    if (_my && !_busy && !over) rrStroke(c, gFoe.rect.inflate(6), 14, alpha(Pal.sun, .5 + .4 * sin(time * 5)), 3);
    for (final s in _foe) {
      if (s.sunkAt < 0 && !(over && _afloat(_mine) == 0)) continue;
      _place(c, gFoe, s, s.sunkAt < 0 ? Pal.sky : shade(Pal.sky, -.45), s.sunkAt < 0 ? 1 : backOut((time - s.sunkAt) / .4));
    }
    _marks(c, gFoe, true);
    _sea(c, gMine, const Color(0xFF3C8D9E), k: a);
    for (final s in _mine) _place(c, gMine, s, s.sunkAt < 0 ? Pal.coral : shade(Pal.coral, -.5), a);
    _marks(c, gMine, false);
  }

  void _place(Canvas c, Grid g, _Ship s, Color col, double k) {
    final o = g.at(s.x, s.y).topLeft + Offset((s.vert ? 1 : s.len) * g.cell / 2, (s.vert ? s.len : 1) * g.cell / 2);
    at(c, o, k, () => _ship(c, g.cell, s.len, col), angle: s.vert ? pi / 2 : 0);
  }
}

void _ship(Canvas c, double u, int len, Color col) {
  final l = u * len * .92, b = u * .34;
  Path hull(double k) => Path()
    ..moveTo(-l / 2 * k, -b * .7 * k)
    ..quadraticBezierTo(-l / 2 * k - u * .06, 0, -l / 2 * k, b * .7 * k)
    ..lineTo(l * .22 * k, b * k)
    ..quadraticBezierTo(l * .42 * k, b * .8 * k, l / 2 * k, 0)
    ..quadraticBezierTo(l * .42 * k, -b * .8 * k, l * .22 * k, -b * k)
    ..close();
  if (!flatArt) c.drawPath(hull(1).shift(Offset(2, 4)), fill(alpha(Pal.ink, .3)));
  c.drawPath(hull(1), fill(shade(col, -.5)));
  c.drawPath(hull(.88), fill(col));
  c.drawPath(hull(.6), fill(shade(col, .2)));
  for (var i = 0; i < len; i++) {
    final p = Offset((i - (len - 1) / 2) * u * .74 - u * .06, 0);
    if (i == len ~/ 2) {
      rr(c, Rect.fromCenter(center: p, width: u * .42, height: u * .32), u * .08, shade(col, -.35));
      rr(c, Rect.fromCenter(center: p, width: u * .26, height: u * .18), u * .05, Colors.white);
    } else {
      c.drawLine(p, p + Offset(u * .26, 0), stroke(shade(col, -.45), u * .08));
      c.drawCircle(p, u * .12, fill(shade(col, -.45)));
    }
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .2;
  for (var i = 0; i < 30; i++) {
    rr(c, Rect.fromLTWH(s.width * .5 + (i % 5 - 2.5) * u, i ~/ 5 * u - u * .1, u, u).deflate(1.5), u * .15, shade(const Color(0xFF2F7CC0), .06 * (i % 3)));
  }
  at(c, Offset(s.width * .5, s.height * .28), 1, () => _ship(c, u, 4, Pal.coral));
  at(c, Offset(s.width * .29, s.height * .7), 1, () => _ship(c, u, 2, Pal.sky), angle: -pi / 2);
  final p = Offset(s.width * .7, s.height * .7);
  c.drawPath(starPath(p, u * .75, n: 8, inner: .62), fill(Pal.orange));
  c.drawPath(starPath(p, u * .48, n: 8, inner: .6, rot: 1), fill(Pal.sun));
}
