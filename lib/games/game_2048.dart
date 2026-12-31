import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const g2048Def = GameDef(
  id: 'g2048',
  title: '2048',
  color: Color(0xFFD9822B),
  card: _board,
  ink: Color(0xFFFFC02E),
  goal: 'Swipe, join tiles and beat your best',
  howTo: [
    'Swipe to slide all tiles to one side.',
    'Two equal tiles melt into one with double the value.',
    'Every join adds its value to your score.',
    'The game goes on until no tile can move. How far do you get?',
  ],
  create: Game2048.new,
  thumb: _thumb,
  wide: true,
  endless: true,
  pointsPerCoin: 100,
);

/// Warm colors for 2, 4, 8 … 2048 and 4096.
const _cols = [
  Color(0xFFFFF1E1), Color(0xFFFFDDB3), Color(0xFFFFE08A), Color(0xFFFF9748), Color(0xFFFB7A45), Color(0xFFE95A46), //
  Color(0xFFFFC278), Color(0xFFFFAD78), Color(0xFFFF8C7A), Color(0xFFEE6379), Color(0xFFFFC02E), Color(0xFFDB4668),
];

const _board = Color(0xFF7F5461), _hole = Color(0xFF9A7376);

class _T {
  _T(this.e, this.cell, this.pos);
  int e, cell;
  Offset pos;
  double pop = 0;
  _T? into;
}

class Game2048 extends MiniGame {
  late int n;
  final _tiles = <_T>[];
  final _dying = <_T>[];
  late Grid g;
  int _score = 0, _undos = 3, _top = 0;
  Offset? _from;
  List<(int, int)>? _saved;
  int _savedScore = 0;

  @override
  Color get bg => const Color(0xFFC87C6F);
  @override
  bool get darkBg => false;

  /// Width of the strips between the cells.
  double get _gap => g.cell * .1325;

  @override
  void start() {
    n = spec.diff.index == 0 ? 5 : 4;
    _undos = const [5, 3, 2, 1][spec.diff.index];
    _spawn();
    _spawn();
  }

  void _spawn() {
    final used = {for (final t in _tiles) t.cell};
    final free = [for (var i = 0; i < n * n; i++) if (!used.contains(i)) i];
    if (free.isEmpty) return;
    final i = free[rng.nextInt(free.length)];
    // More fours leave less room to plan.
    final fours = const [.1, .1, .25, .4][spec.diff.index];
    _tiles.add(_T(rng.nextDouble() < fours ? 2 : 1, i, Offset((i % n).toDouble(), (i ~/ n).toDouble())));
  }

  @override
  void layout() {
    // The board nearly fills the width; its rim is as wide as the strips inside.
    final cell = min(min(size.width - 19, size.height - 8) / (n + .1325), 150.0);
    g = Grid.fit(size, n, n, pad: 0, maxCell: cell);
  }

  int get _bestE => _tiles.map((t) => t.e).fold(0, max);

  @override
  int get softScore => _score;

  @override
  List<Chip2> chips() => [Chip2('Score', '$_score', color: Pal.sun), Chip2('Best tile', '${1 << _bestE}')];

  @override
  void onDown(Offset p) => _from = p;

  @override
  void onMove(Offset p) {
    if (_from == null) return;
    final d = p - _from!;
    if (d.distance < 26) return;
    _from = null;
    _swipe(d.dx.abs() > d.dy.abs() ? (d.dx > 0 ? 1 : 3) : (d.dy > 0 ? 2 : 0));
  }

  List<List<_T>> _plan(int d) {
    final byCell = {for (final t in _tiles) t.cell: t};
    final lines = <List<_T>>[];
    for (var a = 0; a < n; a++) {
      lines.add([
        for (var k = 0; k < n; k++)
          if (byCell[_idx(d, a, k)] case final t?) t
      ]);
    }
    return lines;
  }

  /// Cell k steps away from the wall that direction [d] pushes against.
  int _idx(int d, int a, int k) => switch (d) { 0 => k * n + a, 2 => (n - 1 - k) * n + a, 3 => a * n + k, _ => a * n + n - 1 - k };

  bool _swipe(int d) {
    if (over) return false;
    final before = [for (final t in _tiles) (t.cell, t.e)], oldScore = _score;
    var moved = false, merged = 0;
    for (final (a, line) in _plan(d).indexed) {
      var k = 0;
      _T? last;
      for (final t in line) {
        if (last != null && last.e == t.e && last.into == null && t.into == null) {
          t.into = last;
          t.cell = last.cell;
          last.into = last; // Marks a tile that already grew this turn.
          merged = max(merged, t.e + 1);
          moved = true;
          _score += 1 << (t.e + 1);
          continue;
        }
        final to = _idx(d, a, k++);
        if (t.cell != to) moved = true;
        t.cell = to;
        last = t;
      }
    }
    if (!moved) {
      for (final t in _tiles) t.into = null;
      return false;
    }
    _saved = before;
    _savedScore = oldScore;
    sfx(Sfx.slide);
    for (final t in [..._tiles]) {
      if (t.into == null) continue;
      if (t.into == t) {
        after(.1, () {
          t.e++;
          t.pop = -1;
          fx.burst(g.center(t.pos.dx, t.pos.dy), _cols[(t.e - 1) % 12], n: 5 + t.e, speed: 100 + t.e * 10, size: 4);
          _check();
        });
      } else {
        _tiles.remove(t);
        _dying.add(t);
      }
    }
    after(.11, () {
      _dying.clear();
      for (final t in _tiles) t.into = null;
      _spawn();
      if (merged > 0) {
        sfx(Sfx.merge(merged - 2));
        buzz(1);
      }
      if (!_canMove) after(.7, () => lose('Biggest tile ${1 << _bestE}'));
      host.refresh();
    });
    host.submitBest(_score);
    refresh();
    return true;
  }

  void _check() {
    // The first 128, 256, 512 … of a run is worth a cheer.
    if (_bestE <= _top) return;
    _top = _bestE;
    if (_top < 7) return;
    final t = _tiles.firstWhere((t) => t.e == _top), p = g.center(t.pos.dx, t.pos.dy);
    fx.say('${1 << _top}!', Offset(p.dx.clamp(90, size.width - 90), p.dy), Colors.white, size: 40);
    fx.burst(p, Pal.sun, n: 22, speed: 260, stars: true);
    sfx(Sfx.combo);
    buzz(2);
  }

  bool get _canMove {
    if (_tiles.length < n * n) return true;
    final v = {for (final t in _tiles) t.cell: t.e};
    for (var i = 0; i < n * n; i++) {
      if (i % n < n - 1 && v[i] == v[i + 1]) return true;
      if (i < n * n - n && v[i] == v[i + n]) return true;
    }
    return false;
  }

  @override
  bool hint() {
    if (_dying.isNotEmpty || _tiles.any((t) => t.into != null)) return false;
    // Corner strategy: down, left, right, then up.
    for (final d in [2, 3, 1, 0]) if (_swipe(d)) return true;
    return false;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_saved == null || !ready || _undos == 0) return;
          _undos--;
          _tiles
            ..clear()
            ..addAll([for (final (i, e) in _saved!) _T(e, i, Offset((i % n).toDouble(), (i ~/ n).toDouble()))..pop = .6]);
          _dying.clear();
          _saved = null;
          _score = _savedScore;
          sfx(Sfx.undo);
          refresh();
          wake();
        }, badge: '$_undos', enabled: _saved != null && _undos > 0),
      ];

  @override
  void update(double dt) {
    for (final t in [..._tiles, ..._dying]) {
      t.pos = approachO(t.pos, Offset((t.cell % n).toDouble(), (t.cell ~/ n).toDouble()), dt, 30);
      t.pop = min(1, t.pop + dt / (t.pop < 0 ? .1 : .2));
    }
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell, k0 = appear(0);
    if (k0 <= 0) return;
    at(c, g.rect.center, k0, () => rr(c, g.rect.shift(-g.rect.center).inflate(_gap / 2), 8, _board));
    final w = cell - _gap;
    for (var i = 0; i < n * n; i++) {
      final k = appear(i + 2, step: .025);
      if (k > 0) at(c, g.ofIndex(i).center, k, () => rr(c, Rect.fromCenter(center: Offset.zero, width: w, height: w), w * .045, _hole));
    }
    if (time < .7) return;
    for (final t in [..._dying, ..._tiles]) {
      final s = t.pop < 0 ? 1 + .18 * sin((t.pop + 1) * pi) + .1 : backOut(t.pop);
      at(c, g.center(t.pos.dx, t.pos.dy), s, () => _tile(c, w, t.e));
    }
  }
}

/// A flat tile of width [w] around the origin.
void _tile(Canvas c, double w, int e) {
  rr(c, Rect.fromCenter(center: Offset.zero, width: w, height: w), w * .045, _cols[(e - 1) % 12]);
  final s = '${1 << e}';
  text(c, s, Offset.zero, w * const [.58, .5, .4, .32, .27, .23][min(5, s.length - 1)], e < 4 ? const Color(0xFF444B54) : Colors.white);
}

/// The board itself, close up, on a card of its own color.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * 1.15), u = k * .375, gap = u * .1325;
  c.translate(s.width / 2 - k * .42, k * .15);
  c.rotate(-.1);
  // Exponents, 0 is an empty cell.
  for (final (i, e) in const [11, 6, 0, 3, 2, 9, 5, 1, 1, 0, 8, 4, 0, 1, 2, 7].indexed) {
    at(c, Offset((i % 4 + .5) * u, (i ~/ 4 + .5) * u), 1, () {
      e == 0 ? rr(c, Rect.fromCenter(center: Offset.zero, width: u - gap, height: u - gap), u * .04, _hole) : _tile(c, u - gap, e);
    });
  }
}
