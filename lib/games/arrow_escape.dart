import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/arrows.dart';

const arrowsDef = GameDef(
  id: 'arrows',
  title: 'Arrow Escape',
  color: Color(0xFF14A5C4),
  card: Color(0xFF14B8E6),
  ink: Color(0xFFFFFFFF),
  goal: 'Send every arrow off the board',
  howTo: [
    'Tap an arrow to send it out in the direction it points.',
    'It only gets out when nothing is in front of its head.',
    'Bumping into another arrow costs a heart, so look before you tap.',
  ],
  create: ArrowsGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
);

class _Run {
  _Run(this.a, this.color, {this.stop});
  final Arrow a;
  final Color color;
  final double? stop; // distance to the obstacle when the arrow is blocked
  double t = 0;
}

class ArrowsGame extends MiniGame {
  late Arrows b;
  late Grid g;
  late int _total;
  int _lives = 3, _combo = 0;
  final _runs = <_Run>[];
  Arrow? _tip;
  double _tipAt = -9;
  final _color = <Arrow, Color>{};

  static const _ink = Color(0xFF1D3557);
  static const _hues = [Pal.coral, Pal.violet, Pal.mint, Pal.orange, Pal.sky, Pal.pink];

  @override
  Color get bg => const Color(0xFFDDF4F9);
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  @override
  void start() {
    final w = spec.lerpInt(6, 13), h = spec.lerpInt(7, 17);
    b = Arrows.generate(rng, w, h, spec.lerpInt(4, 12), .9);
    _total = b.list.length;
    for (final (i, a) in b.list.indexed) _color[a] = _hues[i % _hues.length];
  }

  @override
  void layout() => g = Grid.fit(size, b.w, b.h, pad: 22, maxCell: 54);

  @override
  List<Chip2> chips() => [Chip2('Arrows left', '${b.list.length}', color: const Color(0xFF0E7C93))];

  @override
  void onDown(Offset p) {
    Arrow? best;
    var bd = g.cell * .85;
    for (final a in b.list) {
      if (_runs.any((r) => r.a == a)) continue;
      for (final i in a.cells) {
        final d = (g.ofIndex(i).center - p).distance;
        if (d < bd) {
          bd = d;
          best = a;
        }
      }
    }
    if (best != null) _tap(best);
  }

  void _tap(Arrow a) {
    final block = b.blocker(a);
    if (block >= 0) {
      final h = a.cells.first;
      final d = ((block % b.w - h % b.w).abs() + (block ~/ b.w - h ~/ b.w).abs()) - 1;
      _runs.add(_Run(a, Pal.red, stop: d + .3));
      _combo = 0;
      after(.12 + d * .03, () {
        sfx(Sfx.wrong);
        buzz(2);
        fx.shake(8);
        fx.burst(g.ofIndex(block).center, Pal.red, n: 8);
        _lives--;
        if (_lives == 0) after(.6, () => lose('Too many bumps'));
        refresh();
      });
    } else {
      b.list.remove(a);
      _runs.add(_Run(a, _color[a]!));
      sfx(Sfx.merge(_combo ~/ 2));
      sfx(Sfx.slide, volume: .5);
      buzz();
      _combo++;
      if (_combo % 6 == 0) fx.say('x$_combo', g.ofIndex(a.cells.first).center, Pal.sun);
      if (b.list.isEmpty) after(.7, () => win(stars: _lives, note: '$_total arrows set free'));
      refresh();
    }
    wake(1.6);
  }

  @override
  bool hint() {
    final free = b.list.where((a) => b.free(a) && !_runs.any((r) => r.a == a)).toList();
    if (free.isEmpty) return false;
    if (_tip != null && b.list.contains(_tip) && time - _tipAt < 12) {
      _tap(_tip!);
      _tip = null;
      return true;
    }
    _tip = free[free.length ~/ 2];
    _tipAt = time;
    _tap(_tip!);
    return true;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void update(double dt) {
    for (final r in _runs) r.t += dt;
    _runs.removeWhere((r) => r.stop == null ? r.t > 1.3 : r.t > .55);
    if (_runs.isNotEmpty) wake(.3);
  }

  /// Draws an arrow pushed [d] cells along its own track.
  void _arrow(Canvas c, Arrow a, Color col, {double d = 0, double grow = 1}) {
    final pts = [for (final i in a.cells) g.ofIndex(i).center];
    final cell = g.cell, dv = Offset(dirX[a.dir].toDouble(), dirY[a.dir].toDouble());
    // Track: tail .. head, then straight out.
    final track = [...pts.reversed, pts.first + dv * (d * cell + cell * .01)];
    var len = 0.0;
    final path = Path()..moveTo(track[0].dx, track[0].dy);
    for (var i = 1; i < track.length; i++) {
      path.lineTo(track[i].dx, track[i].dy);
      len += (track[i] - track[i - 1]).distance;
    }
    final m = path.computeMetrics().first;
    final body = (pts.length - 1) * cell;
    final from = max(0.0, len - body * grow - (grow < 1 ? 0 : 0));
    final s = m.extractPath(max(0, from + (d == 0 ? 0 : 0)), len - cell * .12);
    c.drawPath(s, stroke(col, cell * .2));
    final head = track.last;
    c.save();
    c.translate(head.dx, head.dy);
    c.rotate(a.dir * pi / 2);
    c.scale(grow);
    c.drawPath(
        Path()
          ..moveTo(0, -cell * .4)
          ..lineTo(cell * .31, cell * .08)
          ..lineTo(-cell * .31, cell * .08)
          ..close(),
        fill(col)
          ..strokeJoin = StrokeJoin.round);
    c.drawPath(
        Path()
          ..moveTo(0, -cell * .36)
          ..lineTo(cell * .27, cell * .05)
          ..lineTo(-cell * .27, cell * .05)
          ..close(),
        stroke(col, cell * .1));
    c.restore();
  }

  @override
  void paint(Canvas c) {
    for (var i = 0; i < b.w * b.h; i++) {
      final k = appear(i % b.w + i ~/ b.w, step: .02);
      if (k > 0) c.drawCircle(g.ofIndex(i).center, g.cell * .055 * k, fill(const Color(0xFFB2DDE8)));
    }
    for (final (i, a) in b.list.indexed) {
      if (_runs.any((r) => r.a == a)) continue;
      final k = time > 4 ? 1.0 : easeOut((time - .25 - i * (.7 / _total)) / .4);
      if (k > 0) _arrow(c, a, _ink, grow: k);
    }
    for (final r in _runs) {
      if (r.stop != null) {
        final d = r.t < .16 ? r.t / .16 : 1 - easeOut((r.t - .16) / .36);
        _arrow(c, r.a, r.color, d: r.stop! * d);
      } else {
        _arrow(c, r.a, r.color, d: pow(r.t * 3.2, 2.1).toDouble() + r.t * 7);
      }
    }
  }
}

/// The board itself, close up: one arrow is on its way out.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * 1.15), u = k * .2;
  c.translate(s.width / 2 - k * .4, k * .23);
  c.rotate(-.14);
  final cols = ((s.width / 2 + k * .4) / u).ceil() + 2;
  Offset p(num x, num y) => Offset(x * u, y * u);
  for (var y = 0; artBack && y < 7; y++) {
    for (var x = -1; x < cols; x++) c.drawCircle(p(x, y), u * .07, fill(const Color(0x59FFFFFF)));
  }
  void arrow(List<(num, num)> way, Color col) {
    final pts = [for (final (x, y) in way) p(x, y)], d = pts.last - pts[pts.length - 2];
    c.drawPath(Path()..addPolygon(pts, false), stroke(col, u * .27)..strokeJoin = StrokeJoin.round);
    c.save();
    c.translate(pts.last.dx, pts.last.dy);
    c.rotate(d.direction + pi / 2);
    final head = polygon([Offset(0, -u * .42), Offset(u * .36, u * .14), Offset(-u * .36, u * .14)]);
    c.drawPath(head, fill(col));
    c.drawPath(head, stroke(col, u * .12)..strokeJoin = StrokeJoin.round);
    c.restore();
  }

  const ink = Color(0xFF12305A), gold = Color(0xFFFFD23C);
  if (artLayer == Art.front) return arrow([(2, 2), (2, 1), (4.25, 1)], gold);
  arrow([(1, 0), (0, 0), (0, 2)], ink);
  arrow([(0, 4), (0, 3), (1, 3), (1, 1)], ink);
  arrow([(4, 0), (2, 0)], ink);
  arrow([(3, 2), (3, 3), (2, 3), (2, 4)], ink);
  arrow([(3, 4), (4, 4), (4, 2)], ink);
  for (var x = 5; x < cols; x += 3) {
    arrow([(x, 4), (x, 2)], ink);
    arrow([(x + 1, 0), (x, 0)], ink);
    arrow([(x + 1, 2), (x + 1, 3), (x + 2, 3)], ink);
    arrow([(x + 2, 2), (x + 2, 0)], ink);
  }
  if (!artSplit) arrow([(2, 2), (2, 1), (3.65, 1)], gold);
}
