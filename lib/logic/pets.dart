import 'dart:math';

/// One pet per row, column and colour area; pets never touch, even diagonally.
class Pets {
  Pets(this.n, this.region, this.solution);
  final int n;
  final List<int> region; // area id per cell
  final List<int> solution; // column of the pet in each row

  static Pets generate(Random r, int n) {
    while (true) {
      final sol = _place(r, n);
      if (sol == null) continue;
      final reg = _grow(r, n, sol);
      for (var step = 0; step < 90; step++) {
        final other = _other(n, reg, sol);
        if (other == null) return Pets(n, reg, sol);
        if (!_break(r, n, reg, sol, other)) break;
      }
    }
  }

  static List<int>? _place(Random r, int n) {
    final sol = <int>[];
    bool go() {
      if (sol.length == n) return true;
      for (final c in List.generate(n, (i) => i)..shuffle(r)) {
        if (sol.contains(c) || (sol.isNotEmpty && (sol.last - c).abs() < 2)) continue;
        sol.add(c);
        if (go()) return true;
        sol.removeLast();
      }
      return false;
    }

    return go() ? sol : null;
  }

  static Iterable<int> _near(int n, int i) sync* {
    if (i % n > 0) yield i - 1;
    if (i % n < n - 1) yield i + 1;
    if (i >= n) yield i - n;
    if (i < n * n - n) yield i + n;
  }

  static List<int> _grow(Random r, int n, List<int> sol) {
    final reg = List.filled(n * n, -1);
    for (var i = 0; i < n; i++) reg[i * n + sol[i]] = i;
    // Uneven growth makes small areas, which give the player a way in.
    final weight = List.generate(n, (_) => .15 + r.nextDouble() * r.nextDouble());
    var left = n * n - n;
    while (left > 0) {
      final i = r.nextInt(n * n);
      if (reg[i] >= 0) continue;
      final opts = _near(n, i).where((j) => reg[j] >= 0).map((j) => reg[j]).toList();
      if (opts.isEmpty) continue;
      final o = opts[r.nextInt(opts.length)];
      if (r.nextDouble() > weight[o]) continue;
      reg[i] = o;
      left--;
    }
    return reg;
  }

  /// A solution different from [sol], if there is one.
  static List<int>? _other(int n, List<int> reg, List<int> sol) {
    final cur = <int>[];
    List<int>? found;
    void go(int cols, int regs) {
      if (found != null) return;
      final row = cur.length;
      if (row == n) {
        for (var i = 0; i < n; i++) {
          if (cur[i] != sol[i]) {
            found = [...cur];
            return;
          }
        }
        return;
      }
      for (var c = 0; c < n; c++) {
        if (cols >> c & 1 == 1 || (row > 0 && (cur.last - c).abs() < 2)) continue;
        final g = reg[row * n + c];
        if (regs >> g & 1 == 1) continue;
        cur.add(c);
        go(cols | 1 << c, regs | 1 << g);
        cur.removeLast();
      }
    }

    go(0, 0);
    return found;
  }

  /// Hands one cell of the unwanted solution to a neighbouring area.
  static bool _break(Random r, int n, List<int> reg, List<int> sol, List<int> other) {
    final cells = [for (var i = 0; i < n; i++) if (other[i] != sol[i]) i * n + other[i]]..shuffle(r);
    for (final cell in cells) {
      final old = reg[cell];
      final opts = _near(n, cell).map((j) => reg[j]).where((g) => g != old).toSet().toList()..shuffle(r);
      for (final g in opts) {
        reg[cell] = g;
        if (_connected(n, reg, old)) return true;
        reg[cell] = old;
      }
    }
    return false;
  }

  static bool _connected(int n, List<int> reg, int g) {
    final cells = [for (var i = 0; i < n * n; i++) if (reg[i] == g) i];
    if (cells.isEmpty) return false;
    final seen = {cells.first}, q = [cells.first];
    while (q.isNotEmpty) {
      for (final j in _near(n, q.removeLast())) {
        if (reg[j] == g && seen.add(j)) q.add(j);
      }
    }
    return seen.length == cells.length;
  }

  int count(int limit) {
    var c = 0;
    if (_other(n, region, solution) != null) c++;
    return c + 1;
  }
}
