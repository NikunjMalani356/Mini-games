import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const g2048Def = GameDef(
  id: 'g2048',
  title: '2048',
  color: Color(0xFFD9822B),
  card: Color(0xFFC87C6F),
  ink: Color(0xFFFFF1E1),
  goal: 'Swipe, join tiles and hit the target',
  howTo: [
    'Swipe to slide all tiles to one side.',
    'Two equal tiles melt into one with double the value.',
    'Make the target tile before the board fills up.',
  ],
  create: Game2048.new,
  thumb: _thumb,
);

const _cols = [
  Color(0xFFFFF1DC), Color(0xFFFFE3B8), Color(0xFFFFC078), Color(0xFFFF9F45), Color(0xFFFF7A4D), Color(0xFFF7533B), //
  Color(0xFFFFD43B), Color(0xFFFCC419), Color(0xFF94D82D), Color(0xFF20C997), Color(0xFF339AF0), Color(0xFF7950F2),
];

class _T {
  _T(this.e, this.cell, this.pos);
  int e, cell;
  Offset pos;
  double pop = 0;
  _T? into;
}

class Game2048 extends MiniGame {
  late int n, target;
  final _tiles = <_T>[];
  final _dying = <_T>[];
  late Grid g;
  int _score = 0, _undos = 3, _moves = 0;
  Offset? _from;
  List<(int, int)>? _saved;
  int _savedScore = 0;

  @override
  Color get bg => const Color(0xFF8A5A44);

  @override
  void start() {
    n = spec.t < .16 ? 5 : 4;
    target = spec.lerpInt(6, 11);
    _spawn();
    _spawn();
  }

  void _spawn() {
    final used = {for (final t in _tiles) t.cell};
    final free = [for (var i = 0; i < n * n; i++) if (!used.contains(i)) i];
    if (free.isEmpty) return;
    final i = free[rng.nextInt(free.length)];
    // A head start keeps the late targets from dragging on.
    final big = target >= 10 && _moves < 40 ? 2 : 0;
    _tiles.add(_T((rng.nextDouble() < .88 ? 1 : 2) + big, i, Offset((i % n).toDouble(), (i ~/ n).toDouble())));
  }

  @override
  void layout() => g = Grid.fit(size, n, n, pad: 24, maxCell: 100);

  int get _bestE => _tiles.map((t) => t.e).fold(0, max);

  @override
  List<Chip2> chips() => [Chip2('Target', '${1 << target}', color: Pal.sun), Chip2('Score', '$_score'), Chip2('Best', '${max(host.best, _score)}')];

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
    _moves++;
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
      if (!_canMove) after(.7, () => lose('No room left'));
      host.refresh();
    });
    host.submitBest(_score);
    refresh();
    return true;
  }

  void _check() {
    if (_bestE >= target) after(.4, () => win(stars: _undos.clamp(1, 3), note: 'You made ${1 << target} in $_moves moves'));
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
    at(c, g.rect.center, k0, () {
      final r = g.rect.shift(-g.rect.center).inflate(9);
      rr(c, r.translate(0, 5), 24, const Color(0xFF4E2F22));
      rr(c, r, 24, const Color(0xFF6B4333));
    });
    for (var i = 0; i < n * n; i++) {
      final k = appear(i + 2, step: .025);
      if (k > 0) at(c, g.ofIndex(i).center, k, () => rr(c, Rect.fromCenter(center: Offset.zero, width: cell - 8, height: cell - 8), cell * .16, const Color(0xFF82574A)));
    }
    if (time < .7) return;
    for (final t in [..._dying, ..._tiles]) {
      final s = t.pop < 0 ? 1 + .18 * sin((t.pop + 1) * pi) + .1 : backOut(t.pop);
      at(c, g.center(t.pos.dx, t.pos.dy), s, () => _tile(c, cell - 8, t.e));
    }
  }
}

void _tile(Canvas c, double w, int e) {
  tile(c, Rect.fromCenter(center: Offset.zero, width: w, height: w), w * .17, _cols[(e - 1) % 12], depth: .08, shine: e > 2);
  final s = '${1 << e}';
  text(c, s, Offset(0, -w * .03), w * const [.5, .48, .4, .32, .27][min(4, s.length - 1)], e < 4 || (e > 6 && e < 9) ? const Color(0xFF5A3A2B) : Colors.white);
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .4;
  for (final (i, e) in [11, 6, 1, 9].indexed) {
    at(c, Offset(s.width / 2 + (i % 2 - .5) * u, s.height / 2 + (i ~/ 2 - .5) * u), 1, () => _tile(c, u * .92, e));
  }
}
