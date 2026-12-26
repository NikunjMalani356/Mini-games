import 'dart:math';

/// Dots and boxes on w by h boxes. Edges: first (h+1)*w horizontal, then h*(w+1) vertical.
class Dots {
  Dots(this.w, this.h)
      : edge = List.filled((h + 1) * w + h * (w + 1), 0),
        owner = List.filled(w * h, 0);
  final int w, h;
  final List<int> edge, owner;

  int get _hn => (h + 1) * w;
  List<int> sides(int box) {
    final x = box % w, y = box ~/ w;
    return [y * w + x, (y + 1) * w + x, _hn + y * (w + 1) + x, _hn + y * (w + 1) + x + 1];
  }

  late final List<List<int>> touching = () {
    final t = List.generate(edge.length, (_) => <int>[]);
    for (var b = 0; b < w * h; b++) for (final e in sides(b)) t[e].add(b);
    return t;
  }();

  int drawn(int box) => sides(box).where((e) => edge[e] != 0).length;
  bool get full => !edge.contains(0);
  int count(int p) => owner.where((o) => o == p).length;

  /// Draws [e] for player [p]; returns the boxes closed by it.
  List<int> play(int e, int p) {
    edge[e] = p;
    final done = [for (final b in touching[e]) if (drawn(b) == 4) b];
    for (final b in done) owner[b] = p;
    return done;
  }

  /// Boxes the opponent could take in a row after [e] is drawn.
  int _gift(int e) {
    final undo = <int>[e];
    edge[e] = 9;
    var n = 0;
    while (true) {
      final next = [for (var b = 0; b < w * h; b++) if (drawn(b) == 3) b];
      if (next.isEmpty) break;
      final s = sides(next.first).firstWhere((x) => edge[x] == 0);
      edge[s] = 9;
      undo.add(s);
      n += touching[s].where((b) => drawn(b) == 4).length;
    }
    for (final u in undo) edge[u] = 0;
    return n;
  }

  int think(double skill, Random r) {
    final free = [for (var e = 0; e < edge.length; e++) if (edge[e] == 0) e]..shuffle(r);
    bool closes(int e) => touching[e].any((b) => drawn(b) == 3);
    bool safe(int e) => touching[e].every((b) => drawn(b) < 2);
    final take = free.where(closes).toList();
    if (take.isNotEmpty && r.nextDouble() < .7 + skill * .4) {
      // Strong bots leave the last two boxes of a long chain to keep control.
      if (skill > .72 && !free.any(safe) && take.length == 1) {
        final open = <int>[];
        final undo = <int>[];
        var e = take.first;
        while (true) {
          open.add(e);
          edge[e] = 9;
          undo.add(e);
          final n = [for (final x in free) if (edge[x] == 0 && closes(x)) x];
          if (n.isEmpty) break;
          e = n.first;
        }
        for (final u in undo) edge[u] = 0;
        final rest = free.where((x) => !open.contains(x)).toList();
        if (open.length == 2 && rest.length > 3 && !closes(open[1]) && touching[open[1]].length == 1) return open[1];
      }
      return take.first;
    }
    final ok = free.where(safe).toList();
    if (ok.isNotEmpty && r.nextDouble() < .25 + skill * .85) return ok.first;
    if (skill > .3) {
      free.sort((a, b) => _gift(a) - _gift(b));
    }
    return free.first;
  }
}
