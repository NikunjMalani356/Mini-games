import 'dart:math';

/// One full turn: the squares visited and the men taken.
class CMove {
  CMove(this.path, this.taken);
  final List<int> path, taken;
}

/// Checkers on 8 by 8. 1/2 = man/king of the player at the bottom, -1/-2 = top.
class Checkers {
  Checkers() : b = List.filled(64, 0) {
    for (var i = 0; i < 64; i++) {
      if ((i % 8 + i ~/ 8).isEven) continue;
      if (i < 24) b[i] = -1;
      if (i >= 40) b[i] = 1;
    }
  }
  Checkers.from(this.b);
  final List<int> b;

  int count(int side) => b.where((v) => v.sign == side).length;

  List<CMove> moves(int side) {
    final jumps = <CMove>[], steps = <CMove>[];
    for (var i = 0; i < 64; i++) {
      if (b[i].sign != side) continue;
      _jump(i, b[i], [i], [], jumps);
      if (jumps.isNotEmpty) continue;
      for (final (dx, dy) in _dirs(b[i])) {
        final x = i % 8 + dx, y = i ~/ 8 + dy;
        if (x >= 0 && y >= 0 && x < 8 && y < 8 && b[y * 8 + x] == 0) steps.add(CMove([i, y * 8 + x], const []));
      }
    }
    return jumps.isNotEmpty ? jumps : steps;
  }

  static Iterable<(int, int)> _dirs(int v) => [
        if (v == 1 || v.abs() == 2) ...const [(-1, -1), (1, -1)],
        if (v == -1 || v.abs() == 2) ...const [(-1, 1), (1, 1)],
      ];

  void _jump(int at, int v, List<int> path, List<int> taken, List<CMove> out) {
    var more = false;
    for (final (dx, dy) in _dirs(v)) {
      final x = at % 8 + dx * 2, y = at ~/ 8 + dy * 2;
      if (x < 0 || y < 0 || x > 7 || y > 7) continue;
      final m = (at ~/ 8 + dy) * 8 + at % 8 + dx, to = y * 8 + x;
      if (b[m].sign != -v.sign || taken.contains(m) || (b[to] != 0 && to != path.first)) continue;
      more = true;
      _jump(to, v, [...path, to], [...taken, m], out);
    }
    if (!more && taken.isNotEmpty) out.add(CMove(path, taken));
  }

  Checkers play(CMove m) {
    final n = [...b], v = n[m.path.first], to = m.path.last;
    n[m.path.first] = 0;
    for (final t in m.taken) n[t] = 0;
    n[to] = (v == 1 && to < 8) || (v == -1 && to > 55) ? v * 2 : v;
    return Checkers.from(n);
  }

  int _eval() {
    var s = 0;
    for (var i = 0; i < 64; i++) {
      final v = b[i];
      if (v == 0) continue;
      final y = i ~/ 8, x = i % 8;
      s += v.sign * (v.abs() == 2 ? 175 : 100 + (v > 0 ? 7 - y : y) * 3) + v.sign * (x > 1 && x < 6 && y > 1 && y < 6 ? 6 : 0);
      if (v == 1 && y == 7 || v == -1 && y == 0) s += v * 8;
    }
    return s;
  }

  int _search(int side, int depth, int a, int bb) {
    final ms = moves(side);
    if (ms.isEmpty) return -9000 - depth;
    if (depth <= 0 && ms.first.taken.isEmpty) return _eval() * side;
    for (final m in ms) {
      final s = -play(m)._search(-side, depth - 1, -bb, -a);
      if (s >= bb) return s;
      if (s > a) a = s;
    }
    return a;
  }

  /// Picks a move for [side]; [skill] 0..1 sets depth and slips.
  CMove think(int side, double skill, Random r) {
    final ms = moves(side)..shuffle(r);
    if (ms.length == 1 || r.nextDouble() > .55 + skill * .5) return ms.first;
    final depth = (1 + skill * 5).round();
    var best = ms.first, bs = -99999;
    for (final m in ms) {
      final s = -play(m)._search(-side, depth - 1, -99999, -bs);
      if (s > bs) {
        bs = s;
        best = m;
      }
    }
    return best;
  }
}
