import 'dart:math';

const dirX = [0, 1, 0, -1], dirY = [-1, 0, 1, 0];

class Arrow {
  Arrow(this.cells, this.dir);

  /// Head first.
  final List<int> cells;
  final int dir;
}

/// Bent arrows packed in a grid. An arrow can leave when nothing stands
/// between its head and the edge. Built backwards, so it always clears.
class Arrows {
  Arrows(this.w, this.h, this.list);
  final int w, h;
  final List<Arrow> list;

  static Arrows generate(Random r, int w, int h, int maxLen, double density) {
    Arrows? best;
    var bestScore = -1.0;
    for (var round = 0; round < 6; round++) {
      final a = _build(r, w, h, maxLen, density);
      final s = a.list.length * 1.0 - a.list.where((x) => a.free(x)).length * .8;
      if (s > bestScore) {
        bestScore = s;
        best = a;
      }
    }
    return best!;
  }

  static Arrows _build(Random r, int w, int h, int maxLen, double density) {
    final used = List.filled(w * h, false);
    final list = <Arrow>[];
    var count = 0;
    for (var tries = 0; tries < w * h * 60 && count < w * h * density; tries++) {
      final head = r.nextInt(w * h);
      if (used[head]) continue;
      final dir = r.nextInt(4);
      final ray = <int>{};
      var x = head % w + dirX[dir], y = head ~/ w + dirY[dir], ok = true;
      while (x >= 0 && y >= 0 && x < w && y < h) {
        if (used[y * w + x]) {
          ok = false;
          break;
        }
        ray.add(y * w + x);
        x += dirX[dir];
        y += dirY[dir];
      }
      // Long ways out leave room for later arrows to block this one.
      if (!ok || (ray.length < 3 && r.nextInt(8) > 0 && count < w * h * .7)) continue;
      // The first body cell sits right behind the head.
      final cells = [head];
      var cx = head % w - dirX[dir], cy = head ~/ w - dirY[dir];
      final want = 2 + r.nextInt(maxLen - 1);
      var heading = (dir + 2) % 4;
      while (cells.length < want) {
        if (cx < 0 || cy < 0 || cx >= w || cy >= h) break;
        final i = cy * w + cx;
        if (used[i] || ray.contains(i) || cells.contains(i)) break;
        cells.add(i);
        final opts = [heading, if (r.nextDouble() < .45) ...[(heading + 1) % 4, (heading + 3) % 4]]..shuffle(r);
        var moved = false;
        for (final d in {...opts, heading, (heading + 1) % 4, (heading + 3) % 4}) {
          final nx = cx + dirX[d], ny = cy + dirY[d];
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final ni = ny * w + nx;
          if (used[ni] || ray.contains(ni) || cells.contains(ni)) continue;
          cx = nx;
          cy = ny;
          heading = d;
          moved = true;
          break;
        }
        if (!moved) break;
      }
      if (cells.length < 2) continue;
      for (final i in cells) used[i] = true;
      count += cells.length;
      list.add(Arrow(cells, dir));
    }
    return Arrows(w, h, list);
  }

  /// First cell that blocks [a], or -1 when the way out is clear.
  int blocker(Arrow a) {
    final used = {for (final o in list) if (o != a) ...o.cells};
    var x = a.cells.first % w + dirX[a.dir], y = a.cells.first ~/ w + dirY[a.dir];
    while (x >= 0 && y >= 0 && x < w && y < h) {
      if (used.contains(y * w + x)) return y * w + x;
      x += dirX[a.dir];
      y += dirY[a.dir];
    }
    return -1;
  }

  bool free(Arrow a) => blocker(a) < 0;
}
