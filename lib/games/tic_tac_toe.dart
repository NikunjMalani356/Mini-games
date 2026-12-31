import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/tic.dart';
import 'versus.dart';

const ticDef = GameDef(
  id: 'tictactoe',
  title: 'Tic Tac Toe',
  color: Color(0xFF4C8DAE),
  card: Color(0xFF00C4F3),
  ink: Color(0xFF22254F),
  goal: 'Get your marks in a row, twice',
  howTo: [
    'Tap a square to place your cross.',
    'On the small board you need three in a row. Bigger boards ask for four or five.',
    'Win two rounds to clear the level. A draw is simply played again.',
  ],
  create: TicGame.new,
  thumb: _thumb,
  wide: true,
  twoPlayers: true,
);

class TicGame extends MiniGame with Versus {
  late Tic z;
  late Grid g;
  late int _n, _need;
  final _at = <int, double>{};
  int _a = 0, _b = 0, _starter = 1;
  double _bornAt = 0, _lineAt = 0;
  List<int>? _line;

  @override
  Color get bg => const Color(0xFF3B7391);
  @override
  int scoreOf(int side) => side == 1 ? _a : _b;

  @override
  void start() {
    (int, int) d;
    if (twoPlayers) {
      d = const [(3, 3), (5, 4), (6, 4)][(spec.level - 1) % 3];
    } else {
      d = spec.t < .2 ? (3, 3) : (spec.t < .55 ? (5, 4) : (spec.t < .85 ? (6, 4) : (7, 5)));
    }
    _n = d.$1;
    _need = d.$2;
    z = Tic(_n, _need);
  }

  @override
  void layout() => g = Grid.fit(size, _n, _n, pad: 26, top: 50, maxCell: 104);

  @override
  List<Chip2> chips() => versusChips([Chip2('In a row', '$_need')]);

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    if (i < 0 || !canTouch || z.b[i] != 0 || _line != null) return;
    _play(i);
  }

  void _play(int i) {
    z.b[i] = turn;
    _at[i] = time;
    sfx(turn == 1 ? Sfx.place : Sfx.pop);
    buzz();
    _line = z.line();
    if (_line != null) {
      _lineAt = time + .25;
      final w = turn;
      w == 1 ? _a++ : _b++;
      sfx(w == 1 || twoPlayers ? Sfx.combo : Sfx.undo);
      for (final (k, c) in _line!.indexed) after(.3 + k * .08, () => fx.burst(g.ofIndex(c).center, w == 1 ? p1Color : p2Color, stars: true, n: 7));
      refresh();
      after(1.4, () => _a == 2 || _b == 2 ? finishMatch(_a, _b, stars: _b == 0 ? 3 : 2) : _again());
      busy = true;
    } else if (z.full) {
      busy = true;
      fx.say('Draw', mid, Colors.white, size: 38);
      after(1.1, _again);
    } else {
      passTo(3 - turn);
    }
  }

  void _again() {
    z = Tic(_n, _need);
    _line = null;
    _at.clear();
    _bornAt = time;
    _starter = 3 - _starter;
    busy = false;
    sfx(Sfx.whoosh);
    passTo(_starter, wait: 1);
  }

  @override
  void botMove() => _play(z.think(2, spec.t * .95, rng));

  @override
  bool hint() {
    if (!canTouch || _line != null) return false;
    _play(z.think(turn, 1, rng));
    return true;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void paint(Canvas c) {
    banner(c, Offset(size.width / 2, max(26, g.rect.top - 38)));
    final r = g.rect, cell = g.cell, w = cell * (_n == 3 ? .13 : .07);
    for (var i = 1; i < _n; i++) {
      final k = easeOut((time - .1 - i * .08) / .5);
      final a = r.top + i * cell, b = r.left + i * cell;
      c.drawLine(Offset(r.left, a), Offset(r.left + r.width * k, a), stroke(Pal.ink, w));
      c.drawLine(Offset(b, r.top), Offset(b, r.top + r.height * k), stroke(Pal.ink, w));
    }
    for (var i = 0; i < z.b.length; i++) {
      if (z.b[i] == 0) continue;
      final t = (time - _at[i]!) / .3, win = _line?.contains(i) ?? false;
      final dim = _line != null && !win && time > _lineAt;
      at(c, g.ofIndex(i).center, win && time > _lineAt ? 1 + .1 * sin((time - _lineAt) * 9).abs() : 1, () {
        z.b[i] == 1 ? _x(c, cell * .27, t, dim) : _o(c, cell * .27, t, dim);
      });
    }
    if (_line != null && time > _lineAt) {
      final a = g.ofIndex(_line!.first).center, b = g.ofIndex(_line!.last).center;
      c.drawLine(a, Offset.lerp(a, b, easeOut((time - _lineAt) / .35))!, stroke(alpha(Colors.white, .85), w * .9));
    }
    if (_bornAt > 0 && time - _bornAt < .3) c.drawRect(r, fill(alpha(bg, 1 - (time - _bornAt) / .3)));
  }
}

/// A cross with an outline all around, also at its four ends.
void _x(Canvas c, double r, double t, [bool dim = false]) {
  final a = easeOut(t * 1.7), b = easeOut((t - .4) * 1.7);
  // [more] lengthens the dark lines so that they show behind the ends.
  for (final (w, col, more) in [(r * .92, Pal.ink, r * .2 * sqrt1_2), (r * .52, alpha(p1Color, dim ? .55 : 1), 0.0)]) {
    final from = r + more, len = 2 * from;
    if (a > 0) c.drawLine(Offset(-from, -from), Offset(-from + len * a, -from + len * a), stroke(col, w, cap: StrokeCap.butt));
    if (b > 0) c.drawLine(Offset(from, -from), Offset(from - len * b, -from + len * b), stroke(col, w, cap: StrokeCap.butt));
  }
}

void _o(Canvas c, double r, double t, [bool dim = false]) {
  final rect = Rect.fromCircle(center: Offset.zero, radius: r * 1.05);
  for (final (w, col) in [(r * .92, Pal.ink), (r * .52, alpha(p2Color, dim ? .55 : 1))]) {
    c.drawArc(rect, -pi / 2, 2 * pi * easeOut(t), false, stroke(col, w, cap: StrokeCap.butt));
  }
}

/// The board itself, close up, with three crosses in a row.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * 1.15), u = k * .27;
  c.translate(s.width / 2, k * .45);
  c.rotate(-.1);
  for (final d in [-.5, .5]) {
    c.drawLine(Offset(u * d, -u * 1.4), Offset(u * d, u * 2), stroke(Pal.ink, u * .13));
    c.drawLine(Offset(-u * 2.2, u * d), Offset(u * 2.2, u * d), stroke(Pal.ink, u * .13));
  }
  for (final (x, y, p) in const [(-1, 1, 1), (0, 0, 1), (1, -1, 1), (-1, -1, 2), (1, 0, 2), (0, 1, 2)]) {
    at(c, Offset(x * u, y * u), 1, () => p == 1 ? _x(c, u * .28, 1) : _o(c, u * .28, 1));
  }
}
