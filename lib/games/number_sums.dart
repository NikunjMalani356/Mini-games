import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/number_sums.dart';

const sumsDef = GameDef(
  id: 'sums',
  title: 'Number Sums',
  color: Color(0xFF12B5A6),
  card: Color(0xFF1FB2FF),
  ink: Color(0xFFFFFFFF),
  goal: 'Erase numbers until every sum is right',
  howTo: [
    'The blue number beside a line is the sum its numbers must reach.',
    'Erase the numbers that do not belong. Circle the ones you want to keep.',
    'Erasing or circling a wrong number costs a heart.',
  ],
  create: SumsGame.new,
  thumb: _thumb,
  wide: true,
);

class SumsGame extends MiniGame {
  late NumberSums z;
  late Grid g;
  late List<int> st; // 0 open, 1 kept, 2 erased
  late List<double> anim;
  bool _erase = true;
  int _lives = 3, _bad = -1, _last = -1;
  double _badAt = -9;
  final _doneAt = <int, double>{}; // line -> time

  @override
  Color get bg => const Color(0xFFDFF5F1);
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  @override
  void start() {
    z = NumberSums.generate(rng, spec.lerpInt(3, 8), spec.lerpInt(7, 9));
    st = List.filled(z.n * z.n, 0);
    anim = List.filled(z.n * z.n, 1);
    // Lines that keep every number are right from the start.
    for (var l = 0; l < z.n * 2; l++) {
      if (!_lineDone(l)) continue;
      _doneAt[l] = 0;
      for (final i in _line(l)) st[i] = 1;
    }
  }

  @override
  void layout() {
    final cell = min(min((size.width - 28) / (z.n + 1), (size.height - 28) / (z.n + 1)), wide ? 100.0 : 72.0);
    g = Grid(z.n, z.n, cell, Offset((size.width - cell * (z.n + 1)) / 2 + cell, (size.height - cell * (z.n + 1)) / 2 + cell));
  }

  List<int> _line(int l) => [for (var k = 0; k < z.n; k++) l < z.n ? l * z.n + k : k * z.n + l - z.n];
  int _now(int l) => _line(l).where((i) => st[i] != 2).fold(0, (s, i) => s + z.num[i]);
  bool _lineDone(int l) => _line(l).every((i) => z.keep[i] || st[i] == 2);

  @override
  void onDown(Offset p) {
    _last = -1;
    onMove(p);
  }

  @override
  void onMove(Offset p) {
    final i = g.hit(p);
    if (i < 0 || i == _last) return;
    final drag = _last >= 0;
    _last = i;
    if (st[i] != 0 || (drag && (g.ofIndex(i).center - p).distance > g.cell * .4)) return;
    _do(i, _erase);
  }

  void _do(int i, bool erase) {
    if (z.keep[i] == erase) {
      _bad = i;
      _badAt = time;
      _lives--;
      sfx(Sfx.wrong);
      buzz(2);
      fx.shake(8);
      if (_lives == 0) after(.5, () => lose('Out of hearts'));
      refresh();
      return;
    }
    st[i] = erase ? 2 : 1;
    anim[i] = 0;
    sfx(erase ? Sfx.pop : Sfx.select);
    buzz();
    if (erase) fx.burst(g.ofIndex(i).center, const Color(0xFF8FB9B4), n: 6, speed: 90, size: 3);
    for (final l in [i ~/ z.n, z.n + i % z.n]) {
      if (_doneAt.containsKey(l) || !_lineDone(l)) continue;
      _doneAt[l] = time;
      for (final (k, j) in _line(l).indexed) {
        if (st[j] == 0) {
          st[j] = 1;
          anim[j] = -k * .15;
        }
      }
      sfx(Sfx.star);
    }
    if ([for (var l = 0; l < z.n * 2; l++) l].every(_lineDone)) {
      sfx(Sfx.combo);
      after(.7, () => win(stars: _lives, note: 'All sums add up'));
    }
    refresh();
  }

  @override
  bool hint() {
    final o = [for (var i = 0; i < st.length; i++) if (st[i] == 0 && !z.keep[i]) i];
    if (o.isEmpty) return false;
    final i = o[Random().nextInt(o.length)];
    fx.ring(g.ofIndex(i).center, Pal.sun, size: g.cell);
    _do(i, true);
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.backspace_rounded, 'Erase', () {
          _erase = true;
          refresh();
        }, active: _erase, toggle: true),
        Tool(Icons.radio_button_unchecked_rounded, 'Keep', () {
          _erase = false;
          refresh();
        }, active: !_erase, toggle: true),
        hintTool(),
      ];

  @override
  void update(double dt) {
    for (var i = 0; i < anim.length; i++) if (anim[i] < 1) anim[i] = min(1, anim[i] + dt / .25);
  }

  @override
  void paint(Canvas c) {
    final n = z.n, cell = g.cell;
    const ink = Color(0xFF17363A);
    for (var l = 0; l < n * 2; l++) {
      final row = l < n;
      final p = row ? g.center(-1, l) : g.center(l - n, -1);
      final k = appear(l, step: .04);
      if (k <= 0) continue;
      final target = row ? z.rowSum(l) : z.colSum(l - n), done = _doneAt[l] != null;
      final bump = done ? max(0.0, 1 - (time - _doneAt[l]!) * 3) * .2 : 0.0;
      at(c, p, k + bump, () {
        _sum(c, cell, '$target', done, small: !done);
        if (!done) text(c, '${_now(l)}', Offset(0, cell * .23), cell * .19, alpha(ink, .6));
      });
    }
    rr(c, g.rect.inflate(4), cell * .22, alpha(const Color(0xFFB4E2DB), clamp01(time * 3)));
    for (var i = 0; i < n * n; i++) {
      final k = appear(i % n + i ~/ n + 3, step: .035);
      if (k <= 0) continue;
      final a = clamp01(anim[i]);
      at(c, g.ofIndex(i).center, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell - 3, height: cell - 3);
        rr(c, b, cell * .16, st[i] == 2 ? const Color(0xFFD0ECE7) : Colors.white);
        if (i == _bad && time - _badAt < .7) rr(c, b, cell * .16, alpha(Pal.red, 1 - (time - _badAt) / .7));
        if (st[i] == 2) {
          if (a < 1) text(c, '${z.num[i]}', Offset(0, -a * 14), cell * .5, alpha(ink, 1 - a), scale: 1 - a * .5);
        } else {
          text(c, '${z.num[i]}', Offset.zero, cell * .5, ink);
          if (st[i] == 1 && a > 0) {
            c.drawArc(Rect.fromCenter(center: Offset.zero, width: cell * .74, height: cell * .74), -pi / 2, pi * 2 * a, false, stroke(Pal.mint, cell * .06));
          }
        }
      });
    }
  }
}

/// The flat box beside a line with the sum it must reach.
void _sum(Canvas c, double cell, String target, bool done, {bool small = false}) {
  rr(c, Rect.fromCenter(center: Offset.zero, width: cell * .86, height: cell * .86), cell * .2, done ? Pal.mint : const Color(0xFF8ACDEB));
  text(c, target, Offset(0, small ? -cell * .08 : 0), cell * (small ? .36 : .42), done ? Colors.white : const Color(0xFF17363A));
}

/// A real little puzzle, close up. The first row is solved.
void _thumb(Canvas c, Size s) {
  const v = [6, 8, 3, 5, 5, 4, 2, 8, 7, 1, 9, 4, 3, 6, 2, 7], n = 4;
  const keep = [1, 0, 1, 1, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1], erased = [1, 8];
  const ink = Color(0xFF0B2E6B), deep = Color(0xFF0B55C4), green = Color(0xFF12C46A);
  final k = min(s.width, s.height * 1.15), u = k * .255;
  int sum(int from, int step) => [for (var j = 0; j < n; j++) from + j * step].fold(0, (a, i) => a + v[i] * keep[i]);
  c.translate(s.width / 2 - k * .22, k * .335);
  c.rotate(-.1);
  for (var i = 0; i < n; i++) {
    for (final (p, v, done) in [(Offset(-u * .54, (i + .5) * u), sum(i * n, 1), i == 0), (Offset((i + .5) * u, -u * .54), sum(i, n), false)]) {
      rr(c, Rect.fromCenter(center: p, width: u * .88, height: u * .88), u * .2, done ? green : deep);
      text(c, '$v', p, u * .44, Colors.white);
    }
  }
  rr(c, Rect.fromLTWH(0, 0, u * n, u * n).inflate(u * .05), u * .2, deep);
  for (var i = 0; i < n * n; i++) {
    at(c, Offset((i % n + .5) * u, (i ~/ n + .5) * u), 1, () {
      final gone = erased.contains(i);
      rr(c, Rect.fromCenter(center: Offset.zero, width: u * .94, height: u * .94), u * .16, gone ? const Color(0xFF8CCBFF) : Colors.white);
      if (!gone) text(c, '${v[i]}', Offset.zero, u * .54, ink);
      if (i < n && !gone) c.drawCircle(Offset.zero, u * .37, stroke(green, u * .065));
    });
  }
}
