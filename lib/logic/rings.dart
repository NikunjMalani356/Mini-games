import 'dart:math';

/// One ring. A ring with a gap can be turned out of the clips that hold it.
class Ring {
  Ring(this.x, this.y);

  /// Place on the board, in units of the distance between two neighbors.
  final double x, y;

  /// Direction of the middle of the gap; null for a closed ring.
  double? gap;

  /// Knobs on the ring. They cannot pass through a clip.
  final knobs = <double>[];

  /// This many rings must be gone before the ring turns.
  int lock = 0;
  double turn = 0;
  bool gone = false;
}

/// The ring [owner] holds the ring [held] with a clip, seen from the middle of
/// [held] in the direction [angle].
class Clip2 {
  Clip2(this.owner, this.held, this.angle);
  final int owner, held;
  final double angle;
  bool open = false;
}

/// Rings that hold each other with clips. A ring cannot turn while one of its
/// own clips still holds another ring.
class Rings {
  final list = <Ring>[];
  final clips = <Clip2>[];

  /// Half of the gap, and how exactly it must meet a clip.
  static const halfGap = .56, reach = .24, knobReach = .3, stepSize = .03;

  static double wrap(double a) => a - 2 * pi * ((a + pi) / (2 * pi)).floorToDouble();

  int get left => list.where((r) => !r.gone).length;
  int get removed => list.length - left;
  Iterable<Clip2> own(int i) => clips.where((c) => !c.open && c.owner == i);
  Iterable<Clip2> on(int i) => clips.where((c) => !c.open && c.held == i);
  bool locked(int i) => list[i].lock > removed;
  bool canTurn(int i) => !list[i].gone && list[i].gap != null && !locked(i) && own(i).isEmpty;

  /// Turns ring [i] by at most [d]. Returns the way it really went. Clips that
  /// the gap reached are opened and added to [opened].
  double rotate(int i, double d, List<Clip2> opened, {bool stopAtClip = false}) {
    final r = list[i], n = max(1, (d.abs() / stepSize).ceil()), s = d / n;
    var went = 0.0;
    for (var k = 0; k < n; k++) {
      final next = r.turn + s;
      for (final kn in r.knobs) {
        for (final c in on(i)) {
          final a = wrap(kn + next - c.angle), b = wrap(kn + r.turn - c.angle);
          if (a.abs() < knobReach && a.abs() < b.abs()) return went;
        }
      }
      r.turn = next;
      went += s;
      var hit = false;
      for (final c in on(i).toList()) {
        if (wrap(r.gap! + r.turn - c.angle).abs() < reach) {
          c.open = true;
          opened.add(c);
          hit = true;
        }
      }
      if (hit && stopAtClip) return went;
    }
    return went;
  }

  /// Marks every ring that nothing holds any more as gone.
  List<int> release() {
    final out = <int>[];
    for (final (i, r) in list.indexed) {
      if (!r.gone && own(i).isEmpty && on(i).isEmpty) {
        r.gone = true;
        out.add(i);
      }
    }
    return out;
  }

  /// How far ring [i] has to turn to open its next clip: the shorter way that
  /// no knob blocks, or null.
  double? nextTurn(int i) {
    double? best;
    for (final s in [1.0, -1.0]) {
      final t = list[i].turn, opened = <Clip2>[];
      final went = rotate(i, s * 2 * pi, opened, stopAtClip: true);
      list[i].turn = t;
      for (final c in opened) c.open = false;
      if (opened.isNotEmpty && (best == null || went.abs() < best.abs())) best = went;
    }
    return best;
  }

  /// Plays the board to its end and puts it back. More free rings never close a
  /// way, so any order that gets stuck proves that there is no way out.
  bool solvable() {
    final turns = [for (final r in list) r.turn];
    var moved = true;
    while (moved && left > 0) {
      moved = false;
      for (var i = 0; i < list.length; i++) {
        while (canTurn(i) && on(i).isNotEmpty) {
          final d = nextTurn(i);
          if (d == null) break;
          rotate(i, d, []);
          moved = true;
        }
        if (release().isNotEmpty) moved = true;
      }
    }
    final ok = left == 0;
    for (final (i, r) in list.indexed) {
      r.gone = false;
      r.turn = turns[i];
    }
    for (final c in clips) c.open = false;
    return ok;
  }

  static Rings generate(Random r, double t) {
    for (var attempt = 0;; attempt++) {
      final g = _try(r, attempt < 30 ? t : t * .6);
      if (g != null && g.solvable()) return g;
    }
  }

  static Rings? _try(Random r, double t) {
    final want = (4 + 19 * t).round() + r.nextInt(2);
    final hex = r.nextBool();
    final cols = want <= 5 ? 2 + (hex ? 1 : 0) : (want <= 13 ? 3 : 4);
    final rows = max(2, ((want / cols) * 1.15).ceil() + (hex && want > 8 ? 1 : 0));
    // A board that is the same on the left and on the right.
    bool ok(int c, int y) => y >= 0 && y < rows && c >= 0 && c < cols - (hex ? y % 2 : 0);
    int twin(int c, int y) => cols - 1 - (hex ? y % 2 : 0) - c;
    List<(int, int)> near(int c, int y) => [
          (c - 1, y), (c + 1, y), //
          if (hex) ...[(y.isEven ? c - 1 : c, y - 1), (y.isEven ? c : c + 1, y - 1), (y.isEven ? c - 1 : c, y + 1), (y.isEven ? c : c + 1, y + 1)] //
          else ...[(c, y - 1), (c, y + 1)],
        ].where((p) => ok(p.$1, p.$2)).toList();
    final cells = <(int, int)>{};
    final y0 = rows ~/ 2, c0 = (cols - (hex ? y0 % 2 : 0)) ~/ 2;
    cells.addAll([(c0, y0), (twin(c0, y0), y0)]);
    for (var guard = 0; cells.length < want && guard < 400; guard++) {
      final from = cells.elementAt(r.nextInt(cells.length)), opts = near(from.$1, from.$2);
      final n = opts[r.nextInt(opts.length)];
      cells.addAll([n, (twin(n.$1, n.$2), n.$2)]);
    }
    if (cells.length < want - 1) return null;

    final g = Rings(), at = <(int, int), int>{};
    for (final (c, y) in cells) {
      at[(c, y)] = g.list.length;
      g.list.add(Ring(c + (hex && y.isOdd ? .5 : 0), hex ? y * .88 : y * 1.0));
    }
    final n = g.list.length;
    var edges = <(int, int)>[
      for (final (c, y) in cells)
        for (final q in near(c, y))
          if (at.containsKey(q) && at[(c, y)]! < at[q]!) (at[(c, y)]!, at[q]!),
    ]..shuffle(r);

    // A tree that holds everything together, then some more clips.
    final deg = List.filled(n, 0), root = List.generate(n, (i) => i);
    int find(int i) => root[i] == i ? i : root[i] = find(root[i]);
    final links = <List<int>>[for (var i = 0; i < n; i++) []];
    void link(int a, int b) {
      deg[a]++;
      deg[b]++;
      links[a].add(b);
      links[b].add(a);
    }

    final rest = <(int, int)>[];
    for (final (a, b) in edges) {
      if (find(a) != find(b) && deg[a] < 4 && deg[b] < 4) {
        root[find(a)] = find(b);
        link(a, b);
      } else {
        rest.add((a, b));
      }
    }
    if ({for (var i = 0; i < n; i++) find(i)}.length > 1) return null;
    for (final (a, b) in rest) {
      if (find(a) == find(b) && deg[a] < 4 && deg[b] < 4 && r.nextDouble() < .25 + .4 * t) link(a, b);
    }

    // The order in which the rings leave. Harder boards leave one after the
    // other along the clips, so only a few rings can turn at any time.
    final order = <int>[r.nextInt(n)], when = List.filled(n, -1);
    when[order.first] = 0;
    while (order.length < n) {
      final open = <int>[
        if (r.nextDouble() < .35 + .6 * t)
          for (final i in order.reversed.take(3)) ...links[i].where((j) => when[j] < 0),
      ];
      final all = [for (var i = 0; i < n; i++) if (when[i] < 0) i];
      final next = open.isNotEmpty ? open[r.nextInt(open.length)] : all[r.nextInt(all.length)];
      when[next] = order.length;
      order.add(next);
    }

    for (var a = 0; a < n; a++) {
      for (final b in links[a]) {
        if (when[a] < when[b]) {
          final p = g.list[a], q = g.list[b];
          g.clips.add(Clip2(b, a, atan2(q.y - p.y, q.x - p.x)));
        }
      }
    }
    for (var i = 0; i < n; i++) {
      final ring = g.list[i];
      if (g.on(i).isEmpty) continue; // Closed: it leaves once its own clips are open.
      final dirs = [for (final j in links[i]) atan2(g.list[j].y - ring.y, g.list[j].x - ring.x)];
      double room(double a, Iterable<double> from) => from.fold(9.0, (m, d) => min(m, wrap(a - d).abs()));
      final free = [for (var k = 0; k < 72; k++) if (room(k * pi / 36, dirs) > .7) k * pi / 36];
      if (free.isEmpty) return null;
      ring.gap = free[r.nextInt(free.length)];
      for (var k = 0; k < (t > .7 ? 2 : 1); k++) {
        if (t < .16 || r.nextDouble() > .15 + .55 * t) continue;
        final spots = [
          for (var k = 0; k < 72; k++)
            if (room(k * pi / 36, dirs) > .5 && room(k * pi / 36, [ring.gap!]) > .95 && room(k * pi / 36, ring.knobs) > .7) k * pi / 36
        ];
        if (spots.isEmpty) break;
        ring.knobs.add(spots[r.nextInt(spots.length)]);
        final d = g._opens(i);
        if (!d) ring.knobs.removeLast();
      }
      if (t > .4 && when[i] > 2 && r.nextDouble() < .16 * t) ring.lock = when[i] - r.nextInt(2);
    }
    return g;
  }

  /// Can ring [i] get out of all of its clips once it may turn?
  bool _opens(int i) {
    final t = list[i].turn, all = on(i).toList();
    while (on(i).isNotEmpty) {
      final d = nextTurn(i);
      if (d == null) break;
      rotate(i, d, []);
    }
    final ok = on(i).isEmpty;
    list[i].turn = t;
    for (final c in all) c.open = false;
    return ok;
  }
}
