import 'dart:math';

/// Picture logic. Every puzzle can be solved line by line without guessing.
class Nonogram {
  Nonogram(this.n, this.cells, this.name);
  final int n;
  final List<bool> cells;

  /// Set when the puzzle is one of the hand drawn pictures.
  final String? name;

  static List<int> clue(Iterable<bool> line) {
    final out = <int>[];
    var run = 0;
    for (final b in line) {
      if (b) {
        run++;
      } else if (run > 0) {
        out.add(run);
        run = 0;
      }
    }
    if (run > 0) out.add(run);
    return out.isEmpty ? [0] : out;
  }

  List<int> row(int r) => clue([for (var c = 0; c < n; c++) cells[r * n + c]]);
  List<int> col(int c) => clue([for (var r = 0; r < n; r++) cells[r * n + c]]);

  static Nonogram generate(Random r, int n, int level) {
    if (n == 10 && r.nextInt(3) > 0) {
      final names = pictures.keys.toList();
      final k = names[(level * 7 + r.nextInt(3)) % names.length];
      return Nonogram(10, [for (final l in pictures[k]!) for (final ch in l.split('')) ch == '#'], k);
    }
    while (true) {
      final dens = .56 + r.nextDouble() * .12;
      var g = List.filled(n * n, false);
      final half = (n + 1) ~/ 2;
      final sym = r.nextInt(4) > 0;
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < (sym ? half : n); x++) {
          final v = r.nextDouble() < dens;
          g[y * n + x] = v;
          if (sym) g[y * n + n - 1 - x] = v;
        }
      }
      if (n > 5) {
        // One smoothing pass turns noise into chunky shapes.
        final s = [...g];
        for (var y = 0; y < n; y++) {
          for (var x = 0; x < n; x++) {
            var c = 0, t = 0;
            for (var dy = -1; dy <= 1; dy++) {
              for (var dx = -1; dx <= 1; dx++) {
                final a = x + dx, b = y + dy;
                if (a < 0 || b < 0 || a >= n || b >= n) continue;
                t++;
                if (g[b * n + a]) c++;
              }
            }
            if (c <= t * .34) s[y * n + x] = false;
            if (c >= t * .8) s[y * n + x] = true;
          }
        }
        g = s;
      }
      final p = Nonogram(n, g, null);
      final k = g.where((b) => b).length / (n * n);
      if (k > .42 && k < .78 && p.lineSolvable()) return p;
    }
  }

  bool lineSolvable() {
    final st = List.filled(n * n, 0); // 0 unknown, 1 filled, 2 empty
    final rows = [for (var i = 0; i < n; i++) row(i)], cols = [for (var i = 0; i < n; i++) col(i)];
    var changed = true;
    while (changed) {
      changed = false;
      for (var i = 0; i < n * 2; i++) {
        final isRow = i < n;
        int idx(int k) => isRow ? i * n + k : k * n + i - n;
        final line = [for (var k = 0; k < n; k++) st[idx(k)]];
        final res = _line(isRow ? rows[i] : cols[i - n], line);
        for (var k = 0; k < n; k++) {
          if (line[k] == 0 && res[k] != 0) {
            st[idx(k)] = res[k];
            changed = true;
          }
        }
      }
    }
    return !st.contains(0);
  }

  /// Cells that have the same value in every arrangement of [clue].
  static List<int> _line(List<int> clue, List<int> line) {
    final n = line.length, k = clue.first == 0 ? 0 : clue.length;
    // fit[i][j]: cells i.. can hold runs j..
    final fit = List.generate(n + 2, (_) => List.filled(k + 1, false));
    bool block(int i, int len) {
      if (i + len > n) return false;
      for (var a = i; a < i + len; a++) if (line[a] == 2) return false;
      return i + len == n || line[i + len] != 1;
    }

    fit[n][k] = fit[n + 1][k] = true;
    for (var i = n - 1; i >= 0; i--) {
      for (var j = k; j >= 0; j--) {
        fit[i][j] = (line[i] != 1 && fit[i + 1][j]) || (j < k && block(i, clue[j]) && fit[min(n + 1, i + clue[j] + 1)][j + 1]);
      }
    }
    final can1 = List.filled(n, false), can2 = List.filled(n, false);
    final seen = <int>{};
    void walk(int i, int j) {
      if (i >= n || !seen.add(i * 50 + j)) return;
      if (line[i] != 1 && fit[i + 1][j]) {
        can2[i] = true;
        walk(i + 1, j);
      }
      if (j < k && block(i, clue[j]) && fit[min(n + 1, i + clue[j] + 1)][j + 1]) {
        for (var a = i; a < i + clue[j]; a++) can1[a] = true;
        if (i + clue[j] < n) can2[i + clue[j]] = true;
        walk(i + clue[j] + 1, j + 1);
      }
    }

    if (fit[0][0]) walk(0, 0);
    return [for (var i = 0; i < n; i++) can1[i] == can2[i] ? 0 : (can1[i] ? 1 : 2)];
  }

  static const pictures = <String, List<String>>{
    'Heart': ['..........', '.###..###.', '####..####', '##########', '##########', '##########', '.########.', '..######..', '...####...', '....##....'],
    'Mushroom': ['..........', '...####...', '.########.', '.##.##.##.', '##########', '##########', '...####...', '...####...', '...####...', '..######..'],
    'House': ['....##....', '...####...', '..######..', '.########.', '##########', '.########.', '.##.##.##.', '.##.##.##.', '.####..##.', '.####..##.'],
    'Fish': ['..........', '...####..#', '..######.#', '.##.######', '##########', '##########', '.#########', '..######.#', '...####..#', '..........'],
    'Tree': ['....##....', '...####...', '..######..', '...####...', '..######..', '.########.', '..######..', '##########', '....##....', '....##....'],
    'Cat': ['##......##', '###....###', '##########', '##########', '##.####.##', '##########', '####..####', '##########', '.########.', '..######..'],
    'Cup': ['..........', '#######...', '#########.', '#######.##', '#######.##', '#######.##', '#########.', '#######...', '.#####....', '..........'],
    'Rocket': ['....##....', '...####...', '...####...', '..##..##..', '..##..##..', '..######..', '.########.', '##########', '##.####.##', '....##....'],
    'Umbrella': ['....##....', '..######..', '.########.', '##########', '##########', '....##....', '....##....', '....##....', '.##.##....', '.#####....'],
    'Crown': ['..........', '#...##...#', '##..##..##', '##.####.##', '##########', '##########', '##########', '##########', '..........', '##########'],
    'Boat': ['....#.....', '....##....', '....###...', '....####..', '....#####.', '....#.....', '##########', '#########.', '.#######..', '..........'],
    'Key': ['..####....', '.######...', '.##..##...', '.##..##...', '.######...', '..####....', '...##.....', '...####...', '...##.....', '...####...'],
    'Duck': ['...####...', '..######..', '..##.####.', '..######..', '...####...', '##..####..', '##########', '##########', '.########.', '..######..'],
    'Star': ['....##....', '....##....', '...####...', '##########', '##########', '.########.', '..######..', '.########.', '.###..###.', '.#......#.'],
    'Apple': ['.....##...', '....##....', '.###.####.', '##########', '##########', '##########', '##########', '.########.', '.########.', '..##..##..'],
    'Butterfly': ['##......##', '###.##.###', '####..####', '.########.', '..######..', '..######..', '.########.', '####..####', '###.##.###', '##......##'],
  };
}
