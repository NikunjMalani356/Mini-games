import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/dots.dart';
import 'versus.dart';

const dotsDef = GameDef(
  id: 'dots',
  title: 'Dots & Boxes',
  color: Color(0xFF8F7CF0),
  card: Color(0xFFDED2FF),
  ink: Color(0xFFEB5E55),
  goal: 'Close more boxes than your rival',
  howTo: [
    'Tap between two dots to draw a line.',
    'Draw the fourth side of a box and it is yours. Then you go again.',
    'Try not to draw the third side of a box, or your rival takes it.',
  ],
  create: DotsGame.new,
  thumb: _thumb,
  twoPlayers: true,
);

class DotsGame extends MiniGame with Versus {
  late Dots z;
  late Grid g;
  late List<double> _edgeAt, _boxAt;

  @override
  Color get bg => const Color(0xFFEDE9FF);
  @override
  int scoreOf(int side) => z.count(side);

  @override
  void start() {
    final n = twoPlayers ? 3 + (spec.level - 1) % 3 : spec.lerpInt(3, 6);
    // An odd number of boxes means there is always a winner.
    z = Dots(n.isEven ? n - 1 : n, n);
    _edgeAt = List.filled(z.edge.length, -9);
    _boxAt = List.filled(z.owner.length, -9);
  }

  @override
  void layout() => g = Grid.fit(size, z.w, z.h, pad: 34, top: 44, maxCell: 96);

  @override
  List<Chip2> chips() => versusChips();

  (Offset, Offset) _ends(int e) {
    final hn = (z.h + 1) * z.w;
    if (e < hn) {
      final a = g.origin + Offset(e % z.w * g.cell, e ~/ z.w * g.cell);
      return (a, a + Offset(g.cell, 0));
    }
    final k = e - hn, a = g.origin + Offset(k % (z.w + 1) * g.cell, k ~/ (z.w + 1) * g.cell);
    return (a, a + Offset(0, g.cell));
  }

  @override
  void onDown(Offset p) {
    if (!canTouch) return;
    var best = -1;
    var bd = g.cell * .42;
    for (var e = 0; e < z.edge.length; e++) {
      if (z.edge[e] != 0) continue;
      final (a, b) = _ends(e);
      final d = ((a + b) / 2 - p).distance;
      if (d < bd) {
        bd = d;
        best = e;
      }
    }
    if (best >= 0) _play(best);
  }

  void _play(int e) {
    final done = z.play(e, turn);
    _edgeAt[e] = time;
    sfx(Sfx.place);
    buzz();
    for (final b in done) {
      _boxAt[b] = time + .12;
      fx.burst(g.ofIndex(b).center, turn == 1 ? p1Color : p2Color, n: 10);
      sfx(Sfx.merge(min(9, z.count(turn))));
    }
    refresh();
    if (z.full) {
      busy = true;
      final a = z.count(1), b = z.count(2);
      after(.8, () => finishMatch(a, b, stars: a > (a + b) * .7 ? 3 : (a > (a + b) * .57 ? 2 : 1)));
    } else {
      passTo(done.isEmpty ? 3 - turn : turn, wait: done.isEmpty ? .5 : .38);
    }
  }

  @override
  void botMove() => _play(z.think(spec.t, rng));

  @override
  bool hint() {
    if (!canTouch) return false;
    _play(z.think(1, rng));
    return true;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void paint(Canvas c) {
    banner(c, Offset(size.width / 2, max(24, g.rect.top - 44)));
    final cell = g.cell;
    for (var b = 0; b < z.owner.length; b++) {
      if (z.owner[b] == 0) continue;
      final k = backOut((time - _boxAt[b]) / .3);
      if (k <= 0) continue;
      final col = z.owner[b] == 1 ? p1Color : p2Color;
      at(c, g.ofIndex(b).center, k, () {
        rr(c, Rect.fromCenter(center: Offset.zero, width: cell * .86, height: cell * .86), cell * .14, alpha(col, .32));
        c.drawPath(z.owner[b] == 1 ? heartPath(Offset.zero, cell * .2) : starPath(Offset.zero, cell * .24), fill(col));
      });
    }
    for (var e = 0; e < z.edge.length; e++) {
      final (a, b) = _ends(e);
      final k = appear(e, step: .01);
      if (z.edge[e] == 0) {
        if (k > 0) c.drawLine(Offset.lerp(a, b, .22)!, Offset.lerp(a, b, .78)!, stroke(alpha(const Color(0xFFCBC3F2), clamp01(k)), 5));
      } else {
        final col = z.edge[e] == 1 ? p1Color : p2Color;
        c.drawLine(a, Offset.lerp(a, b, easeOut((time - _edgeAt[e]) / .22))!, stroke(col, cell * .13));
      }
    }
    for (var y = 0; y <= z.h; y++) {
      for (var x = 0; x <= z.w; x++) {
        final k = appear(x + y, step: .05);
        if (k > 0) c.drawCircle(g.origin + Offset(x * cell, y * cell), cell * .1 * k, fill(Pal.ink));
      }
    }
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .27, o = Offset(s.width / 2 - u, s.height / 2 - u);
  Offset p(int x, int y) => o + Offset(x * u, y * u);
  rr(c, Rect.fromLTWH(o.dx, o.dy, u, u).deflate(5), 8, alpha(p1Color, .5));
  rr(c, Rect.fromLTWH(o.dx + u, o.dy + u, u, u).deflate(5), 8, alpha(p2Color, .55));
  c.drawPath(heartPath(p(0, 0) + Offset(u / 2, u / 2), u * .2), fill(Colors.white));
  c.drawPath(starPath(p(1, 1) + Offset(u / 2, u / 2), u * .24), fill(Colors.white));
  for (final (a, b, q) in [((0, 0), (1, 0), 1), ((0, 0), (0, 1), 2), ((1, 0), (1, 1), 1), ((0, 1), (1, 1), 1), ((1, 1), (2, 1), 2), ((2, 1), (2, 2), 2), ((1, 1), (1, 2), 1), ((1, 2), (2, 2), 2), ((1, 0), (2, 0), 2)]) {
    c.drawLine(p(a.$1, a.$2), p(b.$1, b.$2), stroke(q == 1 ? p1Color : p2Color, u * .13));
  }
  for (var i = 0; i < 9; i++) c.drawCircle(p(i % 3, i ~/ 3), u * .13, fill(Colors.white));
}
