import 'dart:math';

/// Pairs that are equal or add up to ten, with only cleared cells between.
class NumberMatch {
  NumberMatch(this.cells);
  static const w = 9;

  /// 0 means cleared.
  List<int> cells;

  static NumberMatch deal(Random r, int count) => NumberMatch(List.generate(count, (_) => 1 + r.nextInt(9)));

  bool fits(int a, int b) => cells[a] != 0 && cells[b] != 0 && (cells[a] == cells[b] || cells[a] + cells[b] == 10);

  bool linked(int a, int b) {
    if (a == b) return false;
    if (a > b) (a, b) = (b, a);
    bool clear(int step) {
      for (var i = a + step; i < b; i += step) if (cells[i] != 0) return false;
      return true;
    }

    if (clear(1)) return true; // Reading order, wrapping to the next row.
    final dx = b % w - a % w, dy = b ~/ w - a ~/ w;
    if (dx == 0) return clear(w);
    if (dy > 0 && dx == dy) return clear(w + 1);
    if (dy > 0 && dx == -dy) return clear(w - 1);
    return false;
  }

  bool canPair(int a, int b) => fits(a, b) && linked(a, b);

  Iterable<(int, int)> pairs() sync* {
    for (var a = 0; a < cells.length; a++) {
      if (cells[a] == 0) continue;
      for (var b = a + 1; b < cells.length; b++) {
        if (canPair(a, b)) yield (a, b);
      }
    }
  }

  /// Removes empty rows; returns their indexes.
  List<int> dropEmptyRows() {
    final gone = <int>[];
    final out = <int>[];
    for (var r = 0; r * w < cells.length; r++) {
      final row = cells.sublist(r * w, min(cells.length, r * w + w));
      if (row.every((x) => x == 0)) {
        gone.add(r);
      } else {
        out.addAll(row);
      }
    }
    if (gone.isNotEmpty) cells = out;
    return gone;
  }

  void addAgain() => cells = [...cells, ...cells.where((x) => x != 0)];

  /// Numbers a careful but not perfect player clears with [adds] refills.
  static int simulate(NumberMatch start, int adds, Random r) {
    var best = 0;
    for (var run = 0; run < 6; run++) {
      final g = NumberMatch([...start.cells]);
      var cleared = 0, left = adds;
      while (true) {
        final ps = g.pairs().take(12).toList();
        if (ps.isEmpty) {
          if (left-- == 0 || g.cells.every((x) => x == 0) || g.cells.length > 140) break;
          g.addAgain();
          continue;
        }
        final (a, b) = ps[r.nextInt(ps.length)];
        g.cells[a] = g.cells[b] = 0;
        cleared += 2;
        g.dropEmptyRows();
      }
      best = max(best, cleared);
    }
    return best;
  }
}
