import 'dart:math';

class Box {
  const Box(this.x, this.y, this.w, this.h);
  final int x, y, w, h;
  int get area => w * h;
  bool has(int cx, int cy) => cx >= x && cy >= y && cx < x + w && cy < y + h;
}

/// Cut the grid into rectangles; each holds one number equal to its area.
class Shikaku {
  Shikaku(this.w, this.h, this.boxes, this.clue);
  final int w, h;
  final List<Box> boxes;
  final Map<int, int> clue; // cell -> number

  static Shikaku generate(Random r, int w, int h, int maxArea) {
    Shikaku? last;
    for (var i = 0; i < 260; i++) {
      final b = _cut(r, w, h, maxArea);
      if (b == null) continue;
      final clue = <int, int>{};
      for (final x in b) clue[(x.y + r.nextInt(x.h)) * w + x.x + r.nextInt(x.w)] = x.area;
      final p = Shikaku(w, h, b, clue);
      if (p.solutions(2) == 1) return p;
      last = p;
    }
    return last!;
  }

  static List<Box>? _cut(Random r, int w, int h, int maxArea) {
    final used = List.filled(w * h, false);
    final out = <Box>[];
    var ones = 0;
    for (var i = 0; i < w * h; i++) {
      if (used[i]) continue;
      final x = i % w, y = i ~/ w;
      final opts = <Box>[];
      for (var bw = 1; x + bw <= w && !used[y * w + x + bw - 1]; bw++) {
        for (var bh = 1; y + bh <= h; bh++) {
          if (bw * bh > maxArea) break;
          if (bw * bh > 1) opts.add(Box(x, y, bw, bh));
        }
      }
      if (opts.isEmpty) {
        if (++ones > 1) return null;
        opts.add(Box(x, y, 1, 1));
      }
      opts.shuffle(r);
      final b = opts.take(2).reduce((a, b) => a.area >= b.area ? a : b);
      for (var yy = b.y; yy < b.y + b.h; yy++) for (var xx = b.x; xx < b.x + b.w; xx++) used[yy * w + xx] = true;
      out.add(b);
    }
    return out;
  }

  /// Counts solutions up to [limit]; gives up (returns [limit]) on huge searches.
  int solutions(int limit) {
    final cells = clue.keys.toList();
    final opts = <List<List<int>>>[];
    for (final c in cells) {
      final a = clue[c]!, cx = c % w, cy = c ~/ w, l = <List<int>>[];
      for (var bw = 1; bw <= a && bw <= w; bw++) {
        if (a % bw != 0 || a ~/ bw > h) continue;
        final bh = a ~/ bw;
        for (var y = max(0, cy - bh + 1); y <= cy && y + bh <= h; y++) {
          for (var x = max(0, cx - bw + 1); x <= cx && x + bw <= w; x++) {
            final s = [for (var yy = y; yy < y + bh; yy++) for (var xx = x; xx < x + bw; xx++) yy * w + xx];
            if (s.where(clue.containsKey).length == 1) l.add(s);
          }
        }
      }
      opts.add(l);
    }
    final by = List.generate(w * h, (_) => <(int, List<int>)>[]);
    for (var i = 0; i < opts.length; i++) for (final s in opts[i]) for (final c in s) by[c].add((i, s));
    final used = List.filled(w * h, false), placed = List.filled(cells.length, false);
    var found = 0, nodes = 0;
    void go() {
      if (found >= limit || ++nodes > 6000) return;
      List<(int, List<int>)>? pick;
      var any = false;
      for (var c = 0; c < w * h; c++) {
        if (used[c]) continue;
        any = true;
        final l = [for (final o in by[c]) if (!placed[o.$1] && o.$2.every((x) => !used[x])) o];
        if (pick == null || l.length < pick.length) pick = l;
        if (pick.length < 2) break;
      }
      if (!any) {
        found++;
        return;
      }
      for (final (i, s) in pick!) {
        placed[i] = true;
        for (final x in s) used[x] = true;
        go();
        for (final x in s) used[x] = false;
        placed[i] = false;
      }
    }

    go();
    return nodes > 6000 ? limit : found;
  }
}
