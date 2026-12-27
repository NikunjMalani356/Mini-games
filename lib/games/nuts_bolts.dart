import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/nuts.dart';

const nutsDef = GameDef(
  id: 'nuts',
  title: 'Nuts & Bolts',
  color: Color(0xFF6C4AB6),
  card: Color(0xFF282035),
  ink: Color(0xFFFD6284),
  goal: 'Sort every color onto its own bolt',
  howTo: [
    'Tap a bolt to lift its top nuts, then tap another bolt to drop them.',
    'Nuts only land on the same color or on an empty bolt.',
    'Fill each bolt with one color to clear the level. Dark nuts show their color once they reach the top.',
  ],
  create: NutsGame.new,
  thumb: _thumb,
);

class _Nut {
  _Nut(this.color, this.hidden);
  final int color;
  bool hidden;
  Offset p = Offset.zero;
  List<Offset> way = const [];
  double t = 0, delay = 0, spin = 0;
}

class NutsGame extends MiniGame {
  late List<List<_Nut>> _bolts;
  final _undo = <(int, int, int)>[];
  int _sel = -1, _moves = 0, _par = 1;
  bool _extra = true;
  late double nw, nh; // nut size
  List<Offset> _base = [];
  double _lift = 0;
  final _doneAt = <int, double>{};

  @override
  Color get bg => const Color(0xFF2D2350);

  @override
  void start() {
    final colors = spec.lerpInt(3, 11).clamp(3, 10);
    final b = Nuts.generate(rng, colors, 2);
    _par = Nuts.solve(b)?.length ?? 40;
    final hide = spec.t > .5;
    _bolts = [
      for (final x in b)
        [for (final (i, c) in x.indexed) _Nut(c, hide && i < x.length - 1 && rng.nextDouble() < (spec.t - .35))]
    ];
  }

  @override
  void layout() {
    final n = _bolts.length;
    final rows = n <= 5 ? 1 : (n <= 10 ? 2 : 3);
    final per = (n / rows).ceil();
    nw = min(size.width / (per + .35) * .84, 74.0);
    final rowH = min(size.height / rows, nw * 3.9);
    nh = min(nw * .5, rowH / 7.2);
    final top = (size.height - rowH * rows) / 2;
    _base = [
      for (var i = 0; i < n; i++)
        () {
          final r = i ~/ per, inRow = min(per, n - r * per);
          final gap = size.width / (max(per, 3) + .35);
          return Offset(size.width / 2 + (i % per - (inRow - 1) / 2) * gap, top + rowH * (r + 1) - nh * .9);
        }()
    ];
    for (var i = 0; i < n; i++) {
      for (var k = 0; k < _bolts[i].length; k++) {
        _bolts[i][k]
          ..p = _slot(i, k)
          ..way = const [];
      }
    }
  }

  Offset _slot(int bolt, int k) => _base[bolt] - Offset(0, nh * (k + .62));
  List<List<int>> get _state => [for (final b in _bolts) [for (final n in b) n.color]];

  int _hit(Offset p) {
    var best = -1;
    var d = nw * 1.1;
    for (var i = 0; i < _base.length; i++) {
      final dx = (p.dx - _base[i].dx).abs(), dy = _base[i].dy - p.dy;
      if (dy < -nh * 1.4 || dy > nh * 6.6 || dx > nw * .75) continue;
      if (dx < d) {
        d = dx;
        best = i;
      }
    }
    return best;
  }

  @override
  void onDown(Offset p) {
    final i = _hit(p);
    if (i < 0) {
      _sel = -1;
      return;
    }
    if (_sel < 0) {
      if (_bolts[i].isEmpty || Nuts.done(_state[i])) return;
      _sel = i;
      _lift = 0;
      sfx(Sfx.pop);
      buzz();
    } else if (_sel == i) {
      _sel = -1;
      sfx(Sfx.place, volume: .6);
    } else if (Nuts.canMove(_state, _sel, i)) {
      _move(_sel, i);
      _sel = -1;
    } else if (_bolts[i].isNotEmpty && !Nuts.done(_state[i])) {
      _sel = i;
      _lift = 0;
      sfx(Sfx.pop);
    } else {
      sfx(Sfx.wrong);
      _sel = -1;
    }
  }

  void _move(int a, int b, {int? force}) {
    final n = force ?? Nuts.count(_state, a, b);
    final top = min(_base[a].dy, _base[b].dy) - nh * 6.3;
    for (var k = 0; k < n; k++) {
      final nut = _bolts[a].removeLast();
      _bolts[b].add(nut);
      nut
        ..way = [nut.p, Offset(_base[a].dx, top), Offset(_base[b].dx, top), _slot(b, _bolts[b].length - 1)]
        ..t = 0
        ..delay = k * .07;
      final last = k == n - 1;
      after(.5 + k * .07, () {
        sfx(Sfx.place);
        buzz();
        if (last && force == null) _landed(b);
      });
    }
    sfx(Sfx.slide, volume: .7);
    if (force == null) {
      _undo.add((a, b, n));
      _moves++;
    }
    if (_bolts[a].isNotEmpty && _bolts[a].last.hidden) {
      _bolts[a].last.hidden = false;
      after(.2, () => fx.ring(_bolts[a].isEmpty ? _base[a] : _bolts[a].last.p, Colors.white, size: nw * .7));
    }
    refresh();
    wake(1.6);
  }

  void _landed(int b) {
    if (!Nuts.done(_state[b])) return;
    _doneAt[b] = time;
    final col = Pal.pieces[_bolts[b].first.color];
    fx.burst(_slot(b, 3), col, n: 22);
    sfx(Sfx.merge(min(9, 3 + _state.where(Nuts.done).length)));
    if (Nuts.solved(_state)) {
      after(.3, () => win(stars: _moves <= _par * 1.25 ? 3 : (_moves <= _par * 1.8 ? 2 : 1), note: 'Sorted in $_moves moves'));
    }
  }

  @override
  bool hint() {
    final path = Nuts.solve(_state);
    if (path == null || path.isEmpty) {
      host.toast('No way out from here. Try undo.');
      return false;
    }
    _sel = -1;
    _move(path.first.$1, path.first.$2);
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_undo.isEmpty || !ready) return;
          final (a, b, n) = _undo.removeLast();
          _doneAt.remove(b);
          _sel = -1;
          _move(b, a, force: n);
          sfx(Sfx.undo);
        }, enabled: _undo.isNotEmpty),
        hintTool(),
        Tool(Icons.add_rounded, 'Extra bolt', () {
          if (!ready) return;
          _extra = false;
          _bolts.add([]);
          layout();
          sfx(Sfx.star);
          refresh();
          wake();
        }, badge: '1', enabled: _extra),
      ];

  @override
  void update(double dt) {
    _lift = approach(_lift, 1, dt, 16);
    for (var i = 0; i < _bolts.length; i++) {
      final run = i == _sel ? Nuts.run(_state[i]) : 0;
      for (var k = 0; k < _bolts[i].length; k++) {
        final n = _bolts[i][k];
        if (n.way.isNotEmpty) {
          if (n.delay > 0) {
            n.delay -= dt;
            continue;
          }
          n.t += dt / .5;
          final t = easeInOut(n.t), seg = min(2, (t * 3).floor()), f = t * 3 - seg;
          n.p = Offset.lerp(n.way[seg], n.way[seg + 1], min(1, f))!;
          n.spin += dt * 14;
          if (n.t >= 1) {
            n.p = n.way.last;
            n.way = const [];
            n.spin = 0;
          }
        } else {
          final up = k >= _bolts[i].length - run ? nh * (5.4 - _bolts[i].length + .3) * .5 + nh * .8 : 0.0;
          n.p = approachO(n.p, _slot(i, k) - Offset(0, up), dt, 20);
        }
      }
    }
  }

  @override
  void paint(Canvas c) {
    for (var i = 0; i < _bolts.length; i++) {
      final s = appear(i, step: .05);
      if (s <= 0) continue;
      at(c, _base[i], s, () => _bolt(c, Offset.zero, nw, nh, lit: i == _sel));
    }
    for (var i = 0; i < _bolts.length; i++) {
      for (var k = 0; k < _bolts[i].length; k++) {
        final n = _bolts[i][k];
        // Nuts rain onto their _bolts when the level opens.
        final e = time > 3 ? 1.0 : easeOut((time - .25 - i * .04 - k * .05) / .35);
        if (e <= 0) continue;
        final pulse = _doneAt[i] == null ? 0.0 : max(0.0, 1 - (time - _doneAt[i]!) * 2.2);
        _nut(c, n.p - Offset(0, (1 - e) * 160), nw * (1 + pulse * .08), nh, n.hidden ? null : Pal.pieces[n.color],
            alphaV: e, spin: n.spin);
      }
      if (_doneAt[i] != null) {
        final p = _slot(i, 4) - Offset(0, nh * .5);
        final k = backOut((time - _doneAt[i]!) / .35);
        at(c, p, k, () {
          c.drawCircle(Offset.zero, nw * .2, fill(Pal.mint));
          c.drawPath(
              Path()
                ..moveTo(-nw * .09, 0)
                ..lineTo(-nw * .02, nw * .07)
                ..lineTo(nw * .1, -nw * .07),
              stroke(Colors.white, nw * .05));
        });
      }
    }
  }
}

void _bolt(Canvas c, Offset base, double nw, double nh, {bool lit = false, double k = 4}) {
  final h = nh * (k + .75);
  if (flatArt) {
    rr(c, Rect.fromLTRB(base.dx - nw * .11, base.dy - h, base.dx + nw * .11, base.dy), nw * .11, const Color(0xFFB9C1D3));
    rr(c, Rect.fromCenter(center: base + Offset(0, nh * .24), width: nw * 1.12, height: nh * .46), nh * .23, const Color(0xFFE6EAF2));
    return;
  }
  final rod = Rect.fromLTRB(base.dx - nw * .15, base.dy - h, base.dx + nw * .15, base.dy);
  if (lit) c.drawOval(Rect.fromCenter(center: base + Offset(0, nh * .25), width: nw * 1.35, height: nh * 1.3), fill(alpha(Pal.sun, .4)));
  c.drawRRect(
      RRect.fromRectAndCorners(rod, topLeft: Radius.circular(nw * .15), topRight: Radius.circular(nw * .15)),
      Paint()
        ..shader = const LinearGradient(colors: [Color(0xFF8E96B0), Color(0xFFF1F4FF), Color(0xFF7C84A0)]).createShader(rod));
  for (var y = rod.top + nh * .35; y < rod.bottom - 2; y += nh * .3) {
    c.drawLine(Offset(rod.left, y + nh * .08), Offset(rod.right, y - nh * .02), stroke(alpha(Pal.ink, .28), nh * .06));
  }
  final plate = Rect.fromCenter(center: base + Offset(0, nh * .22), width: nw * 1.04, height: nh * .72);
  c.drawOval(plate.shift(Offset(0, nh * .2)), fill(const Color(0xFF6B728F)));
  c.drawOval(plate, fill(const Color(0xFFC6CCE0)));
}

void _nut(Canvas c, Offset p, double w, double h, Color? color, {double alphaV = 1, double spin = 0}) {
  final col = color ?? const Color(0xFF4A4568);
  if (flatArt) {
    final r = Rect.fromCenter(center: p, width: w, height: h * .92);
    rr(c, r, h * .24, col);
    for (final e in [-w * .24, w * .24]) {
      c.drawLine(Offset(p.dx + e, r.top), Offset(p.dx + e, r.bottom), stroke(shade(col, -.2), w * .035, cap: StrokeCap.butt));
    }
    return;
  }
  Color a(double s) => alpha(shade(col, s), alphaV);
  final t = -h * .42, b = h * .42, e = h * .2;
  final wob = sin(spin) * .1;
  final x = [-w * .5, -w * (.27 + wob), w * (.27 - wob), w * .5];
  c.save();
  c.translate(p.dx, p.dy);
  c.drawPath(polygon([Offset(x[0], t), Offset(x[1], t + e), Offset(x[1], b + e), Offset(x[0], b)]), fill(a(.1)));
  c.drawPath(polygon([Offset(x[1], t + e), Offset(x[2], t + e), Offset(x[2], b + e), Offset(x[1], b + e)]), fill(a(0)));
  c.drawPath(polygon([Offset(x[2], t + e), Offset(x[3], t), Offset(x[3], b), Offset(x[2], b + e)]), fill(a(-.2)));
  c.drawPath(
      polygon([Offset(x[0], t), Offset(x[1], t - e), Offset(x[2], t - e), Offset(x[3], t), Offset(x[2], t + e), Offset(x[1], t + e)]),
      fill(a(.36)));
  c.drawOval(Rect.fromCenter(center: Offset(0, t), width: w * .42, height: e * 1.15), fill(a(-.35)));
  c.drawLine(Offset(x[1] + w * .06, t + e + h * .14), Offset(x[1] + w * .06, b + e - h * .2), stroke(alpha(Colors.white, .35 * alphaV), w * .035));
  if (color == null) text(c, '?', Offset(0, h * .2), h * .72, alpha(Colors.white, alphaV * .8));
  c.restore();
}

void _thumb(Canvas c, Size s) {
  final w = s.width * .25, h = w * .52;
  const sets = [
    [0, 0, 1],
    [3, 3, 3, 3],
    [2],
  ];
  for (var i = 0; i < 3; i++) {
    final b = Offset(s.width * (.2 + i * .3), s.height * .84);
    _bolt(c, b, w, h);
    for (final (k, col) in sets[i].indexed) _nut(c, b - Offset(0, h * (k + .62)), w, h, Pal.pieces[col]);
  }
  c.save();
  c.translate(s.width * .62, s.height * .2);
  c.rotate(.35);
  _nut(c, Offset.zero, w * 1.1, h * 1.1, Pal.sun);
  c.restore();
}
