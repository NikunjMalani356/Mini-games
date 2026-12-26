import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

/// Shapes as (x, y) cells, roughly from easy to awkward.
const _shapes = <List<(int, int)>>[
  [(0, 0)],
  [(0, 0), (1, 0)],
  [(0, 0), (0, 1)],
  [(0, 0), (1, 0), (2, 0)],
  [(0, 0), (0, 1), (0, 2)],
  [(0, 0), (1, 0), (0, 1), (1, 1)],
  [(0, 0), (1, 0), (0, 1)],
  [(0, 0), (1, 0), (1, 1)],
  [(0, 0), (0, 1), (1, 1)],
  [(1, 0), (0, 1), (1, 1)],
  [(0, 0), (1, 0), (2, 0), (3, 0)],
  [(0, 0), (0, 1), (0, 2), (0, 3)],
  [(0, 0), (1, 0), (2, 0), (0, 1)],
  [(0, 0), (1, 0), (2, 0), (2, 1)],
  [(0, 0), (1, 0), (2, 0), (1, 1)],
  [(0, 0), (0, 1), (0, 2), (1, 2)],
  [(1, 0), (1, 1), (1, 2), (0, 2)],
  [(0, 0), (0, 1), (1, 1), (0, 2)],
  [(0, 0), (1, 0), (1, 1), (2, 1)],
  [(1, 0), (2, 0), (0, 1), (1, 1)],
  [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1)],
  [(0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (1, 2)],
  [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2)],
  [(0, 0), (1, 0), (2, 0), (2, 1), (2, 2)],
  [(0, 0), (0, 1), (0, 2), (1, 2), (2, 2)],
  [(0, 0), (1, 0), (2, 0), (3, 0), (4, 0)],
  [(0, 0), (0, 1), (0, 2), (0, 3), (0, 4)],
  [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1), (0, 2), (1, 2), (2, 2)],
];

class Piece {
  Piece(this.shape, this.color);
  final List<(int, int)> shape;
  final int color;
  Offset pos = Offset.zero;
  double scale = 0, born = 0;
  int get w => shape.map((c) => c.$1).reduce(max) + 1;
  int get h => shape.map((c) => c.$2).reduce(max) + 1;
}

/// Shared engine of Color Blocks and Wood Blocks: drag three pieces onto a
/// board and fill lines to clear them.
abstract class BlockBoard extends MiniGame {
  int get n;

  /// Whether filled 3 by 3 boxes clear as well.
  bool get boxes;
  Color get boardColor;
  Color cellColor(int x, int y);
  void drawBlock(Canvas c, Rect r, int color);
  void setUp();

  /// Called for each cleared cell before it goes away.
  void onCell(int i) {}
  bool get goalReached;
  int stars() => 3;
  String get winNote;

  late List<int> board; // -1 empty, else colour
  late List<bool> gems;
  final hand = <Piece?>[null, null, null];
  late Grid g;
  int score = 0, combo = 0, turns = 0;
  Piece? _drag;
  Offset _grab = Offset.zero;
  int _gx = -1, _gy = -1;
  final _fade = <(int, int, double)>[]; // cell, colour, start
  final _put = <int, double>{};
  double _tray = 0;

  @override
  void start() {
    board = List.filled(n * n, -1);
    gems = List.filled(n * n, false);
    setUp();
    _deal();
  }

  void prefill(double share) {
    var left = (n * n * share).round();
    while (left > 0) {
      final i = rng.nextInt(n * n);
      final row = [for (var k = 0; k < n; k++) board[i ~/ n * n + k]].where((b) => b >= 0).length;
      final col = [for (var k = 0; k < n; k++) board[k * n + i % n]].where((b) => b >= 0).length;
      if (board[i] >= 0 || row > n - 4 || col > n - 4) continue;
      board[i] = rng.nextInt(7);
      left--;
    }
  }

  void _deal() {
    // Kinder modes make sure that all three pieces can be played.
    for (var tries = 0; tries < 30; tries++) {
      for (var i = 0; i < 3; i++) hand[i] = _piece();
      if (_playable(board, [for (final p in hand) p!.shape]) || (spec.t > .85 && tries > 4)) break;
    }
    for (final (i, p) in hand.indexed) {
      p!
        ..born = time + i * .08
        ..pos = _slot(i) + const Offset(60, 0);
    }
  }

  Piece _piece() {
    final top = 14 + (spec.t * 14).round();
    var i = rng.nextInt(top.clamp(1, _shapes.length));
    if (i == 0 && rng.nextInt(3) > 0) i = 1 + rng.nextInt(top - 1);
    return Piece(_shapes[i], rng.nextInt(7));
  }

  bool _playable(List<int> b, List<List<(int, int)>> left) {
    if (left.isEmpty) return true;
    for (var k = 0; k < left.length; k++) {
      final rest = [...left]..removeAt(k);
      var tried = 0;
      for (final i in List.generate(n * n, (i) => i)..shuffle(rng)) {
        if (!_fits(b, left[k], i % n, i ~/ n)) continue;
        if (++tried > 5) break;
        final nb = [...b];
        for (final (x, y) in left[k]) nb[(i ~/ n + y) * n + i % n + x] = 0;
        for (final c in _full(nb).$1) nb[c] = -1;
        if (_playable(nb, rest)) return true;
      }
    }
    return false;
  }

  bool _fits(List<int> b, List<(int, int)> s, int x, int y) => s.every((c) {
        final a = x + c.$1, d = y + c.$2;
        return a >= 0 && d >= 0 && a < n && d < n && b[d * n + a] < 0;
      });

  (Set<int>, int) _full(List<int> b) {
    final out = <int>{};
    var lines = 0;
    void test(Iterable<int> l) {
      if (l.any((i) => b[i] < 0)) return;
      out.addAll(l);
      lines++;
    }

    for (var a = 0; a < n; a++) {
      test([for (var k = 0; k < n; k++) a * n + k]);
      test([for (var k = 0; k < n; k++) k * n + a]);
    }
    if (boxes) {
      for (var by = 0; by < n; by += 3) {
        for (var bx = 0; bx < n; bx += 3) {
          test([for (var y = 0; y < 3; y++) for (var x = 0; x < 3; x++) (by + y) * n + bx + x]);
        }
      }
    }
    return (out, lines);
  }

  @override
  void layout() {
    _tray = min(130, size.height * .22);
    g = Grid.fit(size, n, n, pad: 14, bottom: _tray + 6, maxCell: 62);
    for (var i = 0; i < 3; i++) hand[i]?.pos = _slot(i);
  }

  Offset _slot(int i) => Offset(size.width * (i * 2 + 1) / 6, size.height - _tray / 2 - 2);
  double get _small => min(.55, size.width / 3 / (g.cell * 5.3));

  @override
  void onDown(Offset p) {
    for (final (i, x) in hand.indexed) {
      if (x == null || (p - _slot(i)).dx.abs() > size.width / 6 || p.dy < size.height - _tray - 10) continue;
      _drag = x;
      _grab = p;
      sfx(Sfx.pop);
      buzz();
      _aim(p);
    }
  }

  @override
  void onMove(Offset p) {
    if (_drag != null) _aim(p);
  }

  void _aim(Offset p) {
    _grab = p;
    final d = _drag!;
    final c = p - Offset(0, g.cell * (1.6 + d.h / 2));
    final x = ((c.dx - g.origin.dx) / g.cell - d.w / 2).round(), y = ((c.dy - g.origin.dy) / g.cell - d.h / 2).round();
    if (_fits(board, d.shape, x, y)) {
      if ((x != _gx || y != _gy)) buzz();
      _gx = x;
      _gy = y;
    } else {
      _gx = _gy = -1;
    }
  }

  @override
  void onUp(Offset p) {
    final d = _drag;
    _drag = null;
    if (d == null) return;
    if (_gx < 0) {
      sfx(Sfx.undo, volume: .5);
      return;
    }
    _place(d, _gx, _gy);
    _gx = _gy = -1;
  }

  void _place(Piece d, int x, int y) {
    for (final (a, b) in d.shape) {
      board[(y + b) * n + x + a] = d.color;
      _put[(y + b) * n + x + a] = time;
    }
    hand[hand.indexOf(d)] = null;
    score += d.shape.length;
    turns++;
    sfx(Sfx.place);
    buzz(1);
    final (cells, lines) = _full(board);
    if (lines > 0) {
      combo++;
      score += lines * 10 * lines + (combo - 1) * 10;
      final m = Offset(x + d.w / 2 - .5, y + d.h / 2 - .5);
      for (final i in cells) {
        final dist = (Offset((i % n).toDouble(), (i ~/ n).toDouble()) - m).distance;
        _fade.add((i, board[i], time + dist * .028));
        onCell(i);
        board[i] = -1;
        gems[i] = false;
      }
      for (final i in cells.take(18)) fx.burst(g.ofIndex(i).center, blockTone(_fade.firstWhere((f) => f.$1 == i).$2), n: 3, speed: 130);
      sfx(lines > 1 ? Sfx.combo : Sfx.clear);
      sfx(Sfx.merge(min(9, combo + 1)));
      buzz(2);
      if (lines > 1 || combo > 1) {
        fx.say(lines > 2 ? 'Amazing!' : (combo > 1 ? 'Combo x$combo' : 'Double!'), g.center(m.dx, m.dy), Colors.white, size: 30);
        fx.shake(5.0 + lines * 2);
      }
    } else {
      combo = 0;
    }
    host.submitBest(score);
    if (goalReached) {
      after(.6, () => win(stars: stars(), note: winNote));
    } else {
      if (hand.every((h) => h == null)) _deal();
      if (!hand.any((h) => h != null && _spot(h) != null)) after(.7, () => lose('No room for the next piece'));
    }
    wake(1.5);
    refresh();
  }

  Color blockTone(int color);

  (int, int)? _spot(Piece p) {
    (int, int)? best;
    var bs = -1e9;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (!_fits(board, p.shape, x, y)) continue;
        final b = [...board];
        for (final (a, d) in p.shape) b[(y + d) * n + x + a] = 0;
        final (cells, lines) = _full(b);
        var s = lines * 100.0 + cells.where((i) => gems[i]).length * 50;
        for (final (a, d) in p.shape) {
          for (final (ox, oy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            final nx = x + a + ox, ny = y + d + oy;
            if (nx < 0 || ny < 0 || nx >= n || ny >= n || board[ny * n + nx] >= 0) s += 1;
          }
        }
        if (s > bs) {
          bs = s;
          best = (x, y);
        }
      }
    }
    _spotScore = bs;
    return best;
  }

  double _spotScore = 0;

  @override
  bool hint() {
    Piece? p;
    (int, int)? at0;
    var s = -1e9;
    for (final h in hand) {
      if (h == null) continue;
      final q = _spot(h);
      if (q != null && _spotScore > s) {
        s = _spotScore;
        p = h;
        at0 = q;
      }
    }
    if (p == null) return false;
    _place(p, at0!.$1, at0.$2);
    return true;
  }

  int _swaps = 1;

  @override
  List<Tool> tools() => [
        hintTool(),
        Tool(Icons.autorenew_rounded, 'New pieces', () {
          if (!ready) return;
          _swaps--;
          _deal();
          sfx(Sfx.whoosh);
          refresh();
          wake(1.5);
        }, badge: '1', enabled: _swaps > 0),
      ];

  @override
  void update(double dt) {
    for (final (i, p) in hand.indexed) {
      if (p == null || time < p.born) continue;
      final held = p == _drag;
      p.scale = approach(p.scale, held ? 1 : _small, dt, held ? 26 : 14);
      final to = held ? _grab - Offset(0, g.cell * (1.6 + p.h / 2)) : _slot(i);
      p.pos = approachO(p.pos, to, dt, held ? 45 : 16);
    }
    _fade.removeWhere((f) => time - f.$3 > .3);
  }

  void drawGem(Canvas c, Rect r) {
    final p = r.center, k = r.width * .27;
    c.drawPath(polygon([p + Offset(0, -k), p + Offset(k, 0), p + Offset(0, k), p + Offset(-k, 0)]), fill(Colors.white));
    c.drawPath(polygon([p + Offset(0, -k), p + Offset(k, 0), p]), fill(alpha(const Color(0xFF8EE7FF), .9)));
    c.drawPath(polygon([p + Offset(0, k), p + Offset(-k, 0), p]), fill(alpha(const Color(0xFF8EE7FF), .6)));
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    rr(c, g.rect.inflate(8).translate(0, 4), 18, alpha(shade(boardColor, -.4), clamp01(time * 3)));
    rr(c, g.rect.inflate(8), 18, alpha(boardColor, clamp01(time * 3)));
    // Lines that would be completed light up while aiming.
    var lit = <int>{};
    if (_drag != null && _gx >= 0) {
      final b = [...board];
      for (final (x, y) in _drag!.shape) b[(_gy + y) * n + _gx + x] = 0;
      lit = _full(b).$1;
    }
    for (var i = 0; i < n * n; i++) {
      final k = appear(i % n + i ~/ n, step: .028);
      if (k <= 0) continue;
      final r = g.ofIndex(i);
      at(c, r.center, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell, height: cell);
        rr(c, b.deflate(1.3), cell * .12, cellColor(i % n, i ~/ n));
        if (board[i] >= 0) {
          final s = _put[i] == null ? 1.0 : 1 + .14 * max(0, 1 - (time - _put[i]!) * 5);
          c.scale(s);
          drawBlock(c, b.deflate(.6), board[i]);
          if (gems[i]) drawGem(c, b);
          if (lit.contains(i)) rr(c, b.deflate(2), cell * .15, alpha(Colors.white, .45));
        }
      });
    }
    if (_drag != null && _gx >= 0) {
      for (final (x, y) in _drag!.shape) {
        rr(c, g.at(_gx + x, _gy + y).deflate(2), cell * .14, alpha(blockTone(_drag!.color), .5));
      }
    }
    for (final (i, col, t) in _fade) {
      final a = (time - t) / .28;
      if (a >= 1) continue;
      at(c, g.ofIndex(i).center, a < 0 ? 1 : (1 - a) * (1 + a * .6), () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell, height: cell);
        drawBlock(c, b, col);
        rr(c, b.deflate(1), cell * .15, alpha(Colors.white, a < 0 ? .3 : .75));
      }, angle: a < 0 ? 0 : a * .7);
    }
    for (final p in [...hand.where((h) => h != _drag), if (_drag != null) _drag]) {
      if (p == null || time < p.born + (time < 2 ? .5 : 0)) continue;
      final can = p == _drag || _spotCache(p);
      at(c, p.pos, p.scale, () {
        for (final (x, y) in p.shape) {
          final b = Rect.fromLTWH((x - p.w / 2) * cell, (y - p.h / 2) * cell, cell, cell).deflate(.6);
          drawBlock(c, b, p.color);
          if (!can) rr(c, b, cell * .15, alpha(bg, .6));
        }
      });
    }
  }

  final _can = <Piece, (int, bool)>{};
  bool _spotCache(Piece p) {
    final h = _can[p];
    if (h != null && h.$1 == turns) return h.$2;
    var ok = false;
    for (var i = 0; i < n * n && !ok; i++) ok = _fits(board, p.shape, i % n, i ~/ n);
    _can[p] = (turns, ok);
    return ok;
  }
}
