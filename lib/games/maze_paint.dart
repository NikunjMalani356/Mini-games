import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/maze_paint.dart';

const mazeDef = GameDef(
  id: 'maze',
  title: 'Maze Paint',
  shelf: Shelf.puzzle,
  color: Color(0xFFF0476F),
  goal: 'Roll the ball and paint the whole floor',
  howTo: [
    'Swipe in any direction. The ball rolls until it hits a wall.',
    'Every tile it crosses gets painted.',
    'Paint all tiles to finish. You can never get stuck, but fewer swipes earn more stars.',
  ],
  create: MazeGame.new,
  thumb: _thumb,
);

class MazeGame extends MiniGame {
  late MazePaint m;
  late Grid g;
  late int pos;
  final painted = <int, double>{};
  late Color _color;
  int _moves = 0, _par = 0;
  Offset? _from;
  final _queue = <int>[];
  List<int> _path = const [];
  double _run = 0;
  Offset _ball = Offset.zero;
  double _squash = 0;
  int _dir = 0;
  final _trail = <(Offset, double)>[];

  @override
  Color get bg => const Color(0xFF2B2D42);

  @override
  void start() {
    final w = spec.lerpInt(5, 10), h = spec.lerpInt(6, 13);
    m = MazePaint.generate(rng, w, h, spec.lerpInt(5, 30));
    pos = m.start;
    painted[pos] = -9;
    _color = [Pal.coral, Pal.sun, Pal.mint, Pal.sky, Pal.violet, Pal.pink, Pal.orange][spec.level % 7];
    final seen = {pos};
    var p = pos;
    while (seen.length < _floor && _par < 200) {
      final d = m.nextMove(p, seen);
      if (d < 0) break;
      final s = m.slide(p, d);
      seen.addAll(s);
      p = s.last;
      _par++;
    }
  }

  int get _floor => m.floor.where((f) => f).length;

  @override
  void layout() {
    g = Grid.fit(size, m.w, m.h, pad: 18, maxCell: 64);
    _ball = g.ofIndex(pos).center;
  }

  @override
  List<Chip2> chips() => [
        Chip2('Swipes', '$_moves'),
        Chip2('Painted', '${(painted.length * 100 / _floor).floor()}%', color: _color),
      ];

  @override
  void onDown(Offset p) => _from = p;

  @override
  void onMove(Offset p) {
    if (_from == null) return;
    final d = p - _from!;
    if (d.distance < 22) return;
    _from = null;
    _go(d.dx.abs() > d.dy.abs() ? (d.dx > 0 ? 1 : 3) : (d.dy > 0 ? 2 : 0));
    _from = p;
  }

  void _go(int d) {
    if (_path.isNotEmpty) {
      if (_queue.length < 2 && (_queue.isEmpty ? _dir : _queue.last) != d) _queue.add(d);
      return;
    }
    final p = m.slide(pos, d);
    if (p.isEmpty) return;
    _path = p;
    _run = 0;
    _dir = d;
    _moves++;
    sfx(Sfx.slide);
    refresh();
    wake(2);
  }

  @override
  bool hint() {
    if (_path.isNotEmpty) return false;
    final d = m.nextMove(pos, painted.keys.toSet());
    if (d < 0) return false;
    _go(d);
    return true;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void update(double dt) {
    _squash = approach(_squash, 0, dt, 12);
    if (_path.isEmpty) return;
    final before = _run.floor();
    _run += dt * 26;
    final prev = _run >= _path.length ? _path.length - 1 : _run.floor() - 1;
    for (var i = before; i <= min(_run.floor(), _path.length - 1); i++) {
      if (!painted.containsKey(_path[i])) {
        painted[_path[i]] = time;
        if (i.isEven) sfx(Sfx.paint);
      }
    }
    if (_run >= _path.length) {
      pos = _path.last;
      _ball = g.ofIndex(pos).center;
      _path = const [];
      _squash = 1;
      sfx(Sfx.bounce, volume: .6);
      buzz();
      final dv = Offset((_dir.isOdd ? (_dir == 1 ? 1 : -1) : 0) * g.cell * .45, (_dir.isEven ? (_dir == 2 ? 1 : -1) : 0) * g.cell * .45);
      fx.burst(_ball + dv, _color, n: 7, speed: 110, size: 4);
      refresh();
      if (painted.length == _floor) {
        _queue.clear();
        after(.35, () => win(stars: _moves <= _par + 2 ? 3 : (_moves <= _par * 1.7 ? 2 : 1), note: 'Painted in $_moves swipes'));
      } else if (_queue.isNotEmpty) {
        _go(_queue.removeAt(0));
      }
    } else {
      final a = prev < 0 ? g.ofIndex(pos).center : g.ofIndex(_path[prev]).center;
      _ball = Offset.lerp(a, g.ofIndex(_path[prev + 1]).center, _run - _run.floor())!;
      _trail.add((_ball, time));
    }
    _trail.removeWhere((t) => time - t.$2 > .22);
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell, h = cell * .22;
    // Floor sits below the walls to give depth.
    for (var i = 0; i < m.floor.length; i++) {
      if (!m.floor[i]) continue;
      final k = appear(i % m.w + i ~/ m.w, step: .03);
      if (k <= 0) continue;
      final r = g.ofIndex(i);
      at(c, r.center, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell + .6, height: cell + .6);
        c.drawRect(b, fill(const Color(0xFF8D99AE)));
        c.drawRect(b.deflate(1), fill(const Color(0xFFA7B1C4)));
        final t = painted[i];
        if (t != null) {
          final e = easeOut((time - t) / .25);
          c.drawRect(b, fill(alpha(shade(_color, -.14), e)));
          c.drawRect(b.deflate(1), fill(alpha(_color, e)));
          if (over) {
            final w = max(0.0, sin(time * 7 - (i % m.w + i ~/ m.w) * .6));
            c.drawRect(b, fill(alpha(Colors.white, .35 * w)));
          }
        }
        // Shade cast by the wall above.
        if (i < m.w || !m.floor[i - m.w]) c.drawRect(Rect.fromLTWH(b.left, b.top, b.width, h), fill(alpha(Pal.ink, .38)));
        if (i % m.w == 0 || !m.floor[i - 1]) c.drawRect(Rect.fromLTWH(b.left, b.top, h * .45, b.height), fill(alpha(Pal.ink, .22)));
      });
    }
    for (final (p, t) in _trail) {
      c.drawCircle(p, cell * .34 * (1 - (time - t) / .22), fill(alpha(Colors.white, .22)));
    }
    final s = appear(12, step: .04);
    if (s > 0) {
      final q = _squash * .22;
      at(c, _ball - Offset(0, over ? (sin(time * 9).abs() * cell * .3) : 0), s * (_dir.isOdd ? 1 - q : 1 + q),
          () => ball(c, Offset.zero, cell * .37, Colors.white),
          scaleY: s * (_dir.isOdd ? 1 + q : 1 - q));
    }
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width / 6;
  const map = ['.###..', '.#.#..', '.####.', '....#.', '..###.'];
  for (var y = 0; y < 5; y++) {
    for (var x = 0; x < 6; x++) {
      if (map[y][x] != '#') continue;
      final r = Rect.fromLTWH(x * u, y * u + u * .35, u + .5, u + .5);
      final p = y < 3;
      c.drawRect(r, fill(p ? Pal.sun : const Color(0xFFB8C0D4)));
      if (y == 0 || map[y - 1][x] != '#') c.drawRect(Rect.fromLTWH(r.left, r.top, r.width, u * .25), fill(alpha(Pal.ink, .35)));
    }
  }
  ball(c, Offset(4.5 * u, 2.9 * u), u * .4, Colors.white);
}
