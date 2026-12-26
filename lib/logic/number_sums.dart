import 'dart:math';

/// Erase numbers until each row and column adds up to its target.
/// Every board can be solved by looking at one line at a time.
class NumberSums {
  NumberSums(this.n, this.num, this.keep);
  final int n;
  final List<int> num;
  final List<bool> keep;

  int rowSum(int r) => [for (var c = 0; c < n; c++) if (keep[r * n + c]) num[r * n + c]].fold(0, (a, b) => a + b);
  int colSum(int c) => [for (var r = 0; r < n; r++) if (keep[r * n + c]) num[r * n + c]].fold(0, (a, b) => a + b);

  static NumberSums generate(Random r, int n, int maxDigit) {
    while (true) {
      final keep = List.generate(n * n, (_) => r.nextDouble() < .52);
      for (var i = 0; i < n; i++) {
        if ([for (var c = 0; c < n; c++) keep[i * n + c]].every((k) => !k)) keep[i * n + r.nextInt(n)] = true;
        if ([for (var y = 0; y < n; y++) keep[y * n + i]].every((k) => !k)) keep[r.nextInt(n) * n + i] = true;
      }
      if (keep.every((k) => k)) continue;
      final p = NumberSums(n, List.generate(n * n, (_) => 1 + r.nextInt(maxDigit)), keep);
      for (var step = 0; step < 160; step++) {
        final open = p.unsolved();
        if (open.isEmpty) return p;
        for (var k = 0; k < 2; k++) p.num[open[r.nextInt(open.length)]] = 1 + r.nextInt(maxDigit);
      }
    }
  }

  /// Cells that stay undecided when only single lines are looked at.
  List<int> unsolved() {
    final st = List.filled(n * n, 0); // 1 keep, 2 erase
    var changed = true;
    while (changed) {
      changed = false;
      for (var l = 0; l < n * 2; l++) {
        final idx = [for (var k = 0; k < n; k++) l < n ? l * n + k : k * n + l - n];
        if (idx.every((i) => st[i] != 0)) continue;
        final target = l < n ? rowSum(l) : colSum(l - n);
        var all = (1 << n) - 1, none = (1 << n) - 1;
        for (var m = 0; m < 1 << n; m++) {
          var s = 0, ok = true;
          for (var k = 0; k < n && ok; k++) {
            final on = m >> k & 1 == 1;
            if (on) s += num[idx[k]];
            if (st[idx[k]] != 0 && (st[idx[k]] == 1) != on) ok = false;
          }
          if (!ok || s != target) continue;
          all &= m;
          none &= ~m;
        }
        for (var k = 0; k < n; k++) {
          if (st[idx[k]] != 0) continue;
          if (all >> k & 1 == 1) {
            st[idx[k]] = 1;
            changed = true;
          } else if (none >> k & 1 == 1) {
            st[idx[k]] = 2;
            changed = true;
          }
        }
      }
    }
    return [for (var i = 0; i < n * n; i++) if (st[i] == 0) i];
  }
}
