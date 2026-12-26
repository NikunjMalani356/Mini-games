import 'dart:math';

/// Kalah: pits 0-5 and store 6 belong to player 0, pits 7-12 and store 13 to player 1.
class Mancala {
  Mancala(int stones) : p = [for (var i = 0; i < 14; i++) i == 6 || i == 13 ? 0 : stones];
  Mancala.from(List<int> l) : p = [...l];
  final List<int> p;

  static int store(int side) => side == 0 ? 6 : 13;
  static bool own(int side, int i) => side == 0 ? i < 6 : i > 6 && i < 13;
  List<int> moves(int side) => [for (var i = side * 7; i < side * 7 + 6; i++) if (p[i] > 0) i];
  bool get over => moves(0).isEmpty || moves(1).isEmpty;

  /// Pits visited while sowing, in order.
  List<int> path(int from) {
    final side = from > 6 ? 1 : 0, out = <int>[];
    var i = from;
    for (var n = p[from]; n > 0; n--) {
      i = (i + 1) % 14;
      if (i == store(1 - side)) i = (i + 1) % 14;
      out.add(i);
    }
    return out;
  }

  /// Plays a pit. Returns who moves next and the pit captured from, or -1.
  (int, int) play(int from) {
    final side = from > 6 ? 1 : 0, way = path(from);
    p[from] = 0;
    for (final i in way) p[i]++;
    final last = way.last;
    var cap = -1;
    if (own(side, last) && p[last] == 1 && p[12 - last] > 0) {
      cap = 12 - last;
      p[store(side)] += p[cap] + 1;
      p[cap] = p[last] = 0;
    }
    return (last == store(side) ? side : 1 - side, cap);
  }

  /// Remaining stones go to their owners when one side is empty.
  void sweep() {
    for (var i = 0; i < 13; i++) {
      if (i == 6) continue;
      p[i < 6 ? 6 : 13] += p[i];
      p[i] = 0;
    }
  }

  int _search(int turn, int me, int depth, int a, int b) {
    if (over) {
      final g = Mancala.from(p)..sweep();
      return (g.p[store(me)] - g.p[store(1 - me)]) * 10;
    }
    if (depth == 0) return (p[store(me)] - p[store(1 - me)]) * 10;
    final maxing = turn == me;
    var best = maxing ? -9999 : 9999;
    for (final m in moves(turn)) {
      final g = Mancala.from(p);
      final (next, _) = g.play(m);
      final s = g._search(next, me, depth - 1, a, b);
      if (maxing) {
        best = max(best, s);
        a = max(a, s);
      } else {
        best = min(best, s);
        b = min(b, s);
      }
      if (b <= a) break;
    }
    return best;
  }

  int think(int side, double skill, Random r) {
    final ms = moves(side)..shuffle(r);
    if (r.nextDouble() > .5 + skill * .55) return ms.first;
    final depth = (1 + skill * 6).round();
    var best = ms.first, bs = -99999;
    for (final m in ms) {
      final g = Mancala.from(p);
      final (next, _) = g.play(m);
      final s = g._search(next, side, depth - 1, -99999, 99999);
      if (s > bs) {
        bs = s;
        best = m;
      }
    }
    return best;
  }
}
