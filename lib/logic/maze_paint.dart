import 'dart:math';
import 'arrows.dart' show dirX, dirY;

/// Slide-until-wall maze where every floor cell has to be rolled over.
class MazePaint {
  MazePaint(this.w, this.h, this.floor, this.start);
  final int w, h, start;
  final List<bool> floor;

  static MazePaint generate(Random r, int w, int h, int moves) {
    MazePaint? best;
    var bestN = 0;
    for (var tries = 0; tries < 400; tries++) {
      final m = _carve(r, w, h, moves);
      if (m == null || !m.fair()) continue;
      final n = m.floor.where((f) => f).length;
      if (n > bestN) {
        bestN = n;
        best = m;
      }
      if (bestN > w * h * .55 || (best != null && tries > 120)) return best!;
    }
    return best ?? generate(r, w, h, max(3, moves - 2));
  }

  static MazePaint? _carve(Random r, int w, int h, int moves) {
    final floor = List.filled(w * h, false), wall = List.filled(w * h, false);
    final start = r.nextInt(w * h);
    floor[start] = true;
    var cur = start, last = -1, done = 0;
    for (var i = 0; i < moves * 8 && done < moves; i++) {
      final d = r.nextInt(4);
      if (d == last || (last >= 0 && d == (last + 2) % 4 && r.nextInt(4) > 0)) continue;
      final maxRun = d.isOdd ? w : h;
      final len = 1 + r.nextInt(maxRun - 1);
      var x = cur % w, y = cur ~/ w;
      final cells = <int>[];
      for (var k = 0; k < len; k++) {
        x += dirX[d];
        y += dirY[d];
        if (x < 0 || y < 0 || x >= w || y >= h || wall[y * w + x]) break;
        cells.add(y * w + x);
      }
      if (cells.isEmpty) continue;
      // Roll on over floor that is already open.
      var ex = cells.last % w, ey = cells.last ~/ w;
      while (true) {
        final nx = ex + dirX[d], ny = ey + dirY[d];
        if (nx < 0 || ny < 0 || nx >= w || ny >= h || !floor[ny * w + nx]) break;
        cells.add(ny * w + nx);
        ex = nx;
        ey = ny;
      }
      final sx = ex + dirX[d], sy = ey + dirY[d];
      if (sx >= 0 && sy >= 0 && sx < w && sy < h) wall[sy * w + sx] = true;
      for (final c in cells) floor[c] = true;
      cur = cells.last;
      last = d;
      done++;
    }
    return done < moves ? null : MazePaint(w, h, floor, start);
  }

  /// Cells rolled over when leaving [from] towards [d]; empty when blocked.
  List<int> slide(int from, int d) {
    var x = from % w, y = from ~/ w;
    final out = <int>[];
    while (true) {
      x += dirX[d];
      y += dirY[d];
      if (x < 0 || y < 0 || x >= w || y >= h || !floor[y * w + x]) return out;
      out.add(y * w + x);
    }
  }

  /// True when no move can ever make the level unwinnable.
  bool fair() {
    final total = floor.where((f) => f).length;
    final stops = <int>{start}, q = [start];
    while (q.isNotEmpty) {
      final s = q.removeLast();
      for (var d = 0; d < 4; d++) {
        final p = slide(s, d);
        if (p.isNotEmpty && stops.add(p.last)) q.add(p.last);
      }
    }
    return stops.every((s) {
      final seen = {s}, cover = {s, start}, qq = [s];
      while (qq.isNotEmpty) {
        final a = qq.removeLast();
        for (var d = 0; d < 4; d++) {
          final p = slide(a, d);
          cover.addAll(p);
          if (p.isNotEmpty && seen.add(p.last)) qq.add(p.last);
        }
      }
      return cover.length == total;
    });
  }

  /// Next direction on the shortest way to an unpainted cell.
  int nextMove(int from, Set<int> painted) {
    final first = <int, int>{from: -1}, q = [from];
    for (var i = 0; i < q.length; i++) {
      for (var d = 0; d < 4; d++) {
        final p = slide(q[i], d);
        if (p.isEmpty) continue;
        final f = first[q[i]]! < 0 ? d : first[q[i]]!;
        if (p.any((c) => !painted.contains(c))) return f;
        if (!first.containsKey(p.last)) {
          first[p.last] = f;
          q.add(p.last);
        }
      }
    }
    return -1;
  }
}
