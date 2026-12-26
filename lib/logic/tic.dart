import 'dart:math';

/// N in a row on a square board. 0 empty, 1 first player, 2 second player.
class Tic {
  Tic(this.n, this.need) : b = List.filled(n * n, 0);
  final int n, need;
  final List<int> b;

  bool get full => !b.contains(0);

  /// The winning cells, or null.
  List<int>? line() {
    for (final l in _lines) {
      final v = b[l.first];
      if (v != 0 && l.every((i) => b[i] == v)) return l;
    }
    return null;
  }

  late final List<List<int>> _lines = [
    for (var y = 0; y < n; y++)
      for (var x = 0; x < n; x++)
        for (final (dx, dy) in const [(1, 0), (0, 1), (1, 1), (-1, 1)])
          if (x + dx * (need - 1) >= 0 && x + dx * (need - 1) < n && y + dy * (need - 1) < n)
            [for (var k = 0; k < need; k++) (y + dy * k) * n + x + dx * k]
  ];

  /// Best cell for [p]. [skill] 0..1 lowers the number of mistakes.
  int think(int p, double skill, Random r) {
    final free = [for (var i = 0; i < b.length; i++) if (b[i] == 0) i]..shuffle(r);
    if (r.nextDouble() > .35 + skill * .65) return free.first;
    if (n == 3) {
      var best = free.first, bs = -99;
      for (final i in free) {
        b[i] = p;
        final s = -_negamax(3 - p, 0);
        b[i] = 0;
        if (s > bs) {
          bs = s;
          best = i;
        }
      }
      return best;
    }
    var best = free.first, bs = -1e9;
    for (final i in free) {
      b[i] = p;
      var s = _score(i, p);
      if (skill > .5 && s < 1e6) {
        // Look one reply ahead.
        var worst = 0.0;
        for (final j in free) {
          if (b[j] == 0) worst = max(worst, _score(j, 3 - p, only: true));
        }
        s -= worst * .9;
      }
      b[i] = 0;
      if (s > bs) {
        bs = s;
        best = i;
      }
    }
    return best;
  }

  int _negamax(int p, int d) {
    if (line() != null) return d - 20;
    if (full) return 0;
    var best = -99;
    for (var i = 0; i < b.length; i++) {
      if (b[i] != 0) continue;
      b[i] = p;
      best = max(best, -_negamax(3 - p, d + 1));
      b[i] = 0;
    }
    return best;
  }

  /// Value of the stone on [i] for [p]: own lines built plus lines blocked.
  double _score(int i, int p, {bool only = false}) {
    final old = b[i];
    b[i] = p;
    var s = 0.0;
    for (final l in _lines) {
      if (!l.contains(i)) continue;
      var mine = 0, his = 0;
      for (final c in l) {
        if (b[c] == p) mine++;
        if (b[c] == 3 - p) his++;
      }
      if (his == 0) s += mine == need ? 1e7 : pow(9, mine).toDouble();
      if (!only && mine == 1 && his > 0) s += his == need - 1 ? 1e5 : pow(9, his) * .8;
    }
    b[i] = old;
    return s;
  }
}
