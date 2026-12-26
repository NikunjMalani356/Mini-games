import 'dart:math';

class Sudoku {
  Sudoku(this.puzzle, this.solution);
  final List<int> puzzle, solution;

  static Sudoku generate(Random r, int clues) {
    final full = List.filled(81, 0);
    _solve(full, 1, r);
    final p = [...full];
    var left = 81;
    for (final i in List.generate(81, (i) => i)..shuffle(r)) {
      if (left <= clues) break;
      final keep = p[i];
      if (keep == 0) continue;
      p[i] = 0;
      if (_solve([...p], 2, null) != 1) {
        p[i] = keep;
      } else {
        left--;
      }
    }
    return Sudoku(p, full);
  }

  static int solutions(List<int> p) => _solve([...p], 2, null);

  /// Counts solutions up to [limit]. With limit 1 the grid stays filled in.
  static int _solve(List<int> g, int limit, Random? r) {
    final row = List.filled(9, 0), col = List.filled(9, 0), box = List.filled(9, 0);
    int b(int i) => (i ~/ 27) * 3 + (i % 9) ~/ 3;
    for (var i = 0; i < 81; i++) {
      if (g[i] == 0) continue;
      final m = 1 << g[i];
      row[i ~/ 9] |= m;
      col[i % 9] |= m;
      box[b(i)] |= m;
    }
    var found = 0;
    bool go() {
      var best = -1, bestN = 10, bestM = 0;
      for (var i = 0; i < 81; i++) {
        if (g[i] != 0) continue;
        final m = ~(row[i ~/ 9] | col[i % 9] | box[b(i)]) & 0x3fe;
        var n = 0;
        for (var x = m; x != 0; x &= x - 1) n++;
        if (n < bestN) {
          best = i;
          bestN = n;
          bestM = m;
          if (n < 2) break;
        }
      }
      if (best < 0) return ++found >= limit;
      final ds = [for (var d = 1; d <= 9; d++) if (bestM >> d & 1 == 1) d];
      if (r != null) ds.shuffle(r);
      for (final d in ds) {
        final m = 1 << d;
        g[best] = d;
        row[best ~/ 9] |= m;
        col[best % 9] |= m;
        box[b(best)] |= m;
        if (go()) return true;
        g[best] = 0;
        row[best ~/ 9] &= ~m;
        col[best % 9] &= ~m;
        box[b(best)] &= ~m;
      }
      return false;
    }

    go();
    return found;
  }
}
