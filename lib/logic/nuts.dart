import 'dart:math';

/// Colour sorting: bolts hold up to [cap] nuts, each finished bolt has one colour.
class Nuts {
  static const cap = 4;

  static List<List<int>> generate(Random r, int colors, int empties) {
    for (var attempt = 0;; attempt++) {
      final all = [for (var c = 0; c < colors; c++) for (var i = 0; i < cap; i++) c]..shuffle(r);
      final b = [for (var i = 0; i < colors; i++) all.sublist(i * cap, i * cap + cap), for (var i = 0; i < empties; i++) <int>[]];
      if (b.any((x) => x.length == cap && done(x))) continue;
      if (solve(b) != null || attempt > 40) return b;
    }
  }

  static bool done(List<int> b) => b.length == cap && b.every((x) => x == b.first);
  static bool solved(List<List<int>> b) => b.every((x) => x.isEmpty || done(x));

  static int run(List<int> b) {
    var n = 0;
    for (var i = b.length - 1; i >= 0 && b[i] == b.last; i--) n++;
    return n;
  }

  static bool canMove(List<List<int>> b, int from, int to) =>
      from != to && b[from].isNotEmpty && b[to].length < cap && (b[to].isEmpty || b[to].last == b[from].last);

  /// How many nuts travel together.
  static int count(List<List<int>> b, int from, int to) => min(run(b[from]), cap - b[to].length);

  static String _key(List<List<int>> b) => (b.map((x) => String.fromCharCodes(x.map((c) => c + 65))).toList()..sort()).join('|');

  /// A list of moves that finishes the board, or null.
  static List<(int, int)>? solve(List<List<int>> start, {int limit = 12000}) {
    final b = [for (final x in start) [...x]];
    final seen = <String>{};
    final path = <(int, int)>[];
    var nodes = 0;
    bool dfs() {
      if (solved(b)) return true;
      if (++nodes > limit || !seen.add(_key(b))) return false;
      final moves = <(int, int, int)>[];
      final firstEmpty = b.indexWhere((x) => x.isEmpty);
      for (var i = 0; i < b.length; i++) {
        if (b[i].isEmpty || done(b[i])) continue;
        final n = run(b[i]);
        for (var j = 0; j < b.length; j++) {
          if (!canMove(b, i, j)) continue;
          if (b[j].isEmpty && (j != firstEmpty || n == b[i].length)) continue;
          if (b[j].isNotEmpty && n > cap - b[j].length) continue; // Splitting a run never helps.
          moves.add((i, j, b[j].isEmpty ? 0 : 10 + b[j].length + n));
        }
      }
      moves.sort((x, y) => y.$3 - x.$3);
      for (final (i, j, _) in moves) {
        final n = count(b, i, j), c = b[i].last;
        b[i].length -= n;
        b[j].addAll(List.filled(n, c));
        path.add((i, j));
        if (dfs()) return true;
        path.removeLast();
        b[j].length -= n;
        b[i].addAll(List.filled(n, c));
        if (nodes > limit) return false;
      }
      return false;
    }

    return dfs() ? path : null;
  }
}
