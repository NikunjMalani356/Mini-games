import 'dart:math';

/// Table of a spider deal in plain numbers. A card is suit * 13 + rank - 1.
class SpiderTable {
  SpiderTable(this.cols, this.down, this.stock, this.perDeal);
  final List<List<int>> cols;

  /// Face-down cards at the bottom of each column.
  final List<int> down;
  final List<int> stock; // dealt from the end
  final int perDeal;
  int done = 0;

  /// Deals the same table for the same [seed] on every platform.
  static SpiderTable deal(int seed, int sets, int suits) {
    final (columns, deals) = _layouts[sets]!;
    final deck = [for (var s = 0; s < sets; s++) for (var k = 0; k < 13; k++) s % suits * 13 + k];
    var x = seed * 7919 + 12345;
    for (var i = deck.length - 1; i > 0; i--) {
      x = x * 48271 % 2147483647;
      final j = x % (i + 1), t = deck[i];
      deck[i] = deck[j];
      deck[j] = t;
    }
    final stock = deck.sublist(0, columns * deals), rest = deck.sublist(columns * deals);
    final cols = List.generate(columns, (_) => <int>[]);
    for (final (i, c) in rest.indexed) cols[i % columns].add(c);
    return SpiderTable(cols, [for (final c in cols) c.length - 1], stock, columns);
  }

  SpiderTable copy() => SpiderTable([for (final c in cols) [...c]], [...down], [...stock], perDeal)..done = done;

  /// Start of the same-suit run at the end of column [i].
  int runStart(int i) {
    final c = cols[i];
    var k = c.length - 1;
    while (k > down[i] && c[k - 1] == c[k] + 1 && c[k] ~/ 13 == c[k - 1] ~/ 13) k--;
    return k;
  }

  void _settle(int i) {
    final c = cols[i];
    if (c.isNotEmpty && c.last % 13 == 0) {
      final k = runStart(i);
      if (c.length - k == 13) {
        c.length = k;
        done++;
      }
    }
    if (down[i] >= c.length) down[i] = max(0, c.length - 1);
  }

  /// Moves cards [k].. of column [a] onto column [b].
  void move(int a, int k, int b) {
    cols[b].addAll(cols[a].sublist(k));
    cols[a].length = k;
    _settle(b);
    _settle(a);
  }

  void dealRow() {
    for (var i = 0; i < perDeal; i++) cols[i].add(stock.removeLast());
    for (var i = 0; i < cols.length; i++) _settle(i);
  }

  String get key {
    final parts = [for (var i = 0; i < cols.length; i++) '${down[i]}:${String.fromCharCodes(cols[i].map((c) => c + 48))}'];
    if (stock.isEmpty) parts.sort();
    return '${stock.length}/${parts.join(' ')}';
  }

  double get _value {
    var v = done * 260.0;
    for (var i = 0; i < cols.length; i++) {
      final c = cols[i];
      if (c.isEmpty) {
        v += 26;
        continue;
      }
      v -= down[i] * 11;
      for (var k = down[i] + 1; k < c.length; k++) {
        if (c[k - 1] == c[k] + 1 && c[k] ~/ 13 == c[k - 1] ~/ 13) {
          v += 6;
        } else if (c[k - 1] % 13 == c[k] % 13 + 1) {
          v += 1;
        } else {
          v -= 5;
        }
      }
      if (down[i] == 0 && c.first % 13 == 12) v += 9;
    }
    return v;
  }

  /// Beam search. Returns the winning steps as (from, card index, to), with
  /// (-1, 0, 0) for a deal, or null when it finds none.
  static List<(int, int, int)>? solve(SpiderTable start, int sets, {int width = 60, int maxSteps = 260}) {
    var beam = [_Node(start, null, (-1, 0, 0), start._value)];
    final seen = {start.key};
    for (var step = 0; step < maxSteps && beam.isNotEmpty; step++) {
      final next = <_Node>[];
      for (final n in beam) {
        final t = n.t;
        void add(SpiderTable s, (int, int, int) m) {
          if (!seen.add(s.key)) return;
          next.add(_Node(s, n, m, s._value - s.stock.length * .9));
        }

        for (var a = 0; a < t.cols.length; a++) {
          if (t.cols[a].isEmpty) continue;
          final lo = t.runStart(a);
          for (var k = lo; k < t.cols[a].length; k++) {
            final c = t.cols[a][k];
            var usedEmpty = false;
            for (var b = 0; b < t.cols.length; b++) {
              if (b == a) continue;
              if (t.cols[b].isEmpty) {
                if (usedEmpty || k == 0) continue;
                usedEmpty = true;
              } else if (t.cols[b].last % 13 != c % 13 + 1) {
                continue;
              }
              add(t.copy()..move(a, k, b), (a, k, b));
            }
          }
        }
        if (t.stock.isNotEmpty) add(t.copy()..dealRow(), (-1, 0, 0));
      }
      for (final n in next) {
        if (n.t.done < sets) continue;
        final out = <(int, int, int)>[];
        for (_Node? x = n; x!.from != null; x = x.from) out.add(x.move);
        return out.reversed.toList();
      }
      next.sort((a, b) => b.v.compareTo(a.v));
      // Keep some boards of every deal stage, so early deals do not vanish.
      final keep = <_Node>[], per = <int, int>{};
      for (final n in next) {
        final c = per[n.t.stock.length] ?? 0;
        if (c >= width) continue;
        per[n.t.stock.length] = c + 1;
        keep.add(n);
      }
      beam = keep;
    }
    return null;
  }

  /// Columns and extra deals for each number of runs.
  static const _layouts = {2: (6, 2), 3: (7, 2), 4: (8, 3), 5: (8, 4), 6: (9, 4), 8: (10, 5)};

  /// Steps from two runs of one suit up to six runs of four suits.
  static const tiers = [(2, 1), (3, 1), (4, 1), (4, 2), (5, 2), (6, 2), (4, 4), (8, 2), (5, 4), (6, 4)];

  /// Deals per tier that [solve] has finished, so every level can be won.
  static const winnable = [
  [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28,
    29, 30, 31, 32, 33, 34, 36, 37, 38, 39, 40, 41, 42, 43, 44, 46, 47, 48, 49, 50,
  ],
  [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29,
    30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 45, 46, 47, 48, 49, 50,
  ],
  [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28,
    29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48,
  ],
  [
    1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 24, 25, 26, 27, 28, 29, 31,
    32, 33, 34, 35, 36, 37, 38, 40, 41, 42, 44, 45, 46, 47, 48, 50, 51, 52, 53, 54,
  ],
  [
    1, 2, 3, 4, 6, 7, 10, 11, 13, 14, 15, 18, 19, 21, 23, 24, 25, 27, 28, 29, 30, 31, 32, 33, 34, 37, 38, 39,
    40, 44, 45, 47, 48, 49, 51, 52, 53, 54, 55, 56, 58, 59, 60, 61, 62, 64, 67, 68,
  ],
  [
    1, 2, 5, 6, 7, 9, 11, 14, 15, 16, 17, 18, 19, 20, 23, 24, 27, 28, 29, 30, 31, 33, 35, 37, 38, 40, 41, 42,
    43, 44, 45, 46, 49, 50, 53, 54, 55, 57, 58, 61, 62, 65, 66, 69, 75, 76, 78, 80,
  ],
  [
    1, 2, 5, 6, 9, 10, 12, 13, 15, 16, 17, 18, 20, 21, 22, 23, 24, 25, 27, 28, 30, 31, 32, 33, 34, 35, 36,
    37, 41, 43, 46, 47, 48, 50, 51, 52, 53, 54, 55, 57, 60, 61, 62, 63, 64, 65, 67, 68,
  ],
  [
    1, 2, 3, 4, 5, 7, 9, 10, 11, 13, 15, 16, 23, 25, 28, 30, 33, 37, 40, 43, 44, 48, 53,
  ],
  [
    6, 7, 11, 16, 17, 28, 29, 30, 38, 39, 40, 45, 51, 52, 58, 60, 72, 76, 79, 80, 81, 88, 89, 90, 92, 100,
    106, 107, 115, 121, 125, 127, 129, 132, 139, 147, 155, 156, 160, 162, 164, 167, 174,
  ],
  [
    19, 23, 38, 46, 53, 56, 57, 64, 69, 76, 95, 96, 98, 100, 121, 167, 171, 172, 176, 198, 238, 239, 242,
    244, 247, 259, 268, 276, 277, 282, 284, 325, 358, 365, 371, 377,
  ],
  ];
}

class _Node {
  _Node(this.t, this.from, this.move, this.v);
  final SpiderTable t;
  final _Node? from;
  final (int, int, int) move;
  final double v;
}
