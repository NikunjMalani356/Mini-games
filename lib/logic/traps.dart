import 'dart:math';

/// What a trap does. Every place on a floor is measured along the way the
/// player runs there: 0 is where he arrives, [TrapWorld.w] is the far end.
enum Trap {
  pit, // An honest pit from a to b.
  snap, // Floor from a to b falls away when the player comes within c.
  grow, // A pit whose far edge moves by c once the player jumps.
  pop, // Spikes from a to b shoot up when the player comes within c.
  slide, // Spikes from a to b slide forward by c once the player jumps.
  drop, // A block falls from the ceiling onto a to b, triggered c ahead.
  ball, // Rolls from a back to b, starts when the player passes c.
  hidden, // An unseen block from a to b at height c.
  spring, // A pad from a to b that throws the player into spikes.
  coin, // A coin at a, at height c. It blows up.
  crusher, // A press from a to b with the period c.
  dart, // Flies from a back to b at height d once the player passes c.
  plate, // A plate from a to b over a pit; falls soon after it is stepped on.
  chase, // A wall of spikes that follows with the speed c.
  crumble, // The floor from a to b falls c seconds after the player arrives.
  swap, // Left and right are swapped on this floor.
}

class T {
  T(this.kind, this.floor, this.a, this.b, [this.c = 0, this.d = 0]);
  final Trap kind;
  final int floor;
  final double a, b, c, d;

  /// Seconds since it was set off; negative while it waits.
  double t = -1;
  bool get on => t >= 0;

  T copy() => T(kind, floor, a, b, c, d)..t = t;
}

enum Door { plain, runs, hops, bites }

class Box {
  const Box(this.l, this.t, this.r, this.b);
  final double l, t, r, b;
  bool hits(Box o) => l < o.r && r > o.l && t < o.b && b > o.t;
}

/// One level: floors on top of each other, run in turns to the right and to the
/// left. It moves in fixed steps, so the same keys always give the same run.
class TrapWorld {
  TrapWorld(this.floors, this.traps, this.door);

  static const w = 12.0, h = 5.0, slab = 1.0, shaft = 10.3;
  static const dt = 1 / 60, speed = 6.2, gravity = 52.0, jump = 15.3, pw = .56, ph = .78;

  final int floors;
  final List<T> traps;
  final Door door;

  double x = 1, y = h - slab - .01, vx = 0, vy = 0, time = 0;
  bool ground = true, dead = false, won = false, _held = false, _thrown = false;
  double _coyote = 0, _buffer = 0;
  double doorT = -1, arrived = 0;
  int floor = 0;

  /// Traps grow by this much while a new level is checked, so that every level
  /// forgives small mistakes.
  double margin = 0;

  /// What killed the player.
  T? killer;

  /// Things that just happened, for sounds and effects.
  final events = <String>[];

  TrapWorld copy() => TrapWorld(floors, [for (final t in traps) t.copy()], door)
    ..x = x
    ..y = y
    ..vx = vx
    ..vy = vy
    ..time = time
    ..ground = ground
    ..dead = dead
    ..won = won
    .._held = _held
    .._thrown = _thrown
    ..margin = margin
    .._coyote = _coyote
    .._buffer = _buffer
    ..doorT = doorT
    ..arrived = arrived
    ..floor = floor;

  /// Top of the slab the player walks on.
  static double base(int f) => (f + 1) * h - slab;
  static double flip(int f, double u) => f.isEven ? u : w - u;
  double get u => flip(floor, x);
  Box get body => Box(x - pw / 2, y - ph, x + pw / 2, y);

  static Box box(int f, double a, double b, double top, double bottom) {
    final p = flip(f, a), q = flip(f, b), g = base(f);
    return Box(min(p, q), g - top, max(p, q), g - bottom);
  }

  /// Open parts of floor [f].
  List<(double, double)> holes(int f) => [
        if (f < floors - 1) (shaft, w),
        for (final t in traps)
          if (t.floor == f)
            ...switch (t.kind) {
              Trap.pit => [(t.a, t.b)],
              Trap.plate => [(t.a - t.c, t.b + t.c)],
              Trap.snap => [if (t.on) (t.a, t.b)],
              Trap.crumble => [if (t.t >= t.c) (t.a, t.b)],
              Trap.grow => [(t.a, t.b + t.c * _in(t, .12))],
              _ => const [],
            },
      ];

  static double _in(T t, double d) => t.t <= 0 ? 0 : min(1, t.t / d);

  /// Height of the lower edge of a falling block above the floor.
  static double dropBottom(T t) => t.t < .05 ? h - slab : max(0, h - slab - 27 * (t.t - .05));
  static double platDrop(T t) => t.t < .28 ? 0 : 16 * (t.t - .28) * (t.t - .28);
  static double ballAt(T t) => t.a - t.c2 * max(0, t.t);

  /// How far a press hangs down, 0..1.
  static double press(T t, double time) {
    final p = ((time + t.d) % t.c) / t.c;
    if (p < .5) return .12;
    if (p < .6) return .12 + .02 * sin(p * 400); // It trembles before it falls.
    if (p < .66) return .12 + .88 * (p - .6) / .06;
    if (p < .76) return 1;
    return 1 - .88 * (p - .76) / .24;
  }

  double chaseAt(T t) => t.t < 0 ? -1.2 : min(9.4, -1.2 + t.c * t.t);

  double get doorU => switch (door) { Door.runs => doorT < 0 ? 11 : 11 - 10 * _ease(doorT / .4), _ => 11 };
  double get doorUp => door == Door.hops && doorT >= 0 ? 1.35 * _ease(doorT / .25) : 0;
  static double _ease(double t) => t >= 1 ? 1 : 1 - (1 - t) * (1 - t);

  List<Box> solids(int f) {
    final out = <Box>[];
    if (f < 0) return const [Box(-9, -9, 30, 0)];
    if (f >= floors) return out;
    // The slab in pieces between its holes; pits are closed further down.
    final hs = holes(f)..sort((a, b) => a.$1.compareTo(b.$1));
    var from = -9.0;
    for (final (a, b) in hs) {
      if (a > from) out.add(box(f, from, a, 0, -slab));
      if (b < w) out.add(box(f, a, b, -slab + .15, -slab));
      from = max(from, b);
    }
    if (from < w + 9) out.add(box(f, from, w + 9, 0, -slab));
    for (final t in traps) {
      if (t.floor != f) continue;
      if (t.kind == Trap.plate && platDrop(t) < 3) out.add(box(f, t.a, t.b, -platDrop(t), -.3 - platDrop(t)));
      if (t.kind == Trap.hidden) out.add(box(f, t.a, t.b, t.c + .8, t.c));
      if (t.kind == Trap.drop && t.on && dropBottom(t) <= 0) out.add(box(f, t.a, t.b, 1, 0));
    }
    return out;
  }

  /// Everything on floor [f] that kills right now.
  List<(Box, T)> killers(int f) {
    final out = <(Box, T)>[];
    if (f < 0 || f >= floors) return out;
    for (final t in traps) {
      if (t.floor != f) continue;
      void add(double a, double b, double top, double bottom) => out.add((box(f, a, b, top, bottom), t));
      switch (t.kind) {
        case Trap.pit || Trap.snap || Trap.grow || Trap.crumble || Trap.plate:
          for (final (a, b) in holes(f)) {
            if (b < w && a >= t.a - t.c - .1 && b <= t.b + t.c + .1) add(a, b, -slab + .5, -slab);
          }
        case Trap.pop:
          if (t.t > .05) add(t.a + .1, t.b - .1, .5, 0);
        case Trap.slide:
          final s = t.c * _in(t, .28);
          add(t.a + s + .1, t.b + s - .1, .5, 0);
        case Trap.drop:
          if (t.on && dropBottom(t) > 0) add(t.a + .04, t.b - .04, dropBottom(t) + 1, dropBottom(t));
        case Trap.ball:
          if (t.on && ballAt(t) > t.b) add(ballAt(t) - .34, ballAt(t) + .34, .76, .02);
        case Trap.spring:
          add(t.a - .7, t.b + .7, h - slab, h - slab - .5);
        case Trap.coin:
          if (t.t > .06 && t.t < .3) add(t.a - 1.1, t.a + 1.1, t.c + 1.1, t.c - 1.1);
        case Trap.crusher:
          add(t.a + .06, t.b - .06, h - slab, (h - slab) * (1 - press(t, time)));
        case Trap.dart:
          final at = t.a - 12 * t.t;
          if (t.on && at > t.b) add(at - .4, at + .4, t.d + .12, t.d - .12);
        case Trap.chase:
          if (t.on && chaseAt(t) < 9.4) add(-3, chaseAt(t), h - slab, 0);
        case Trap.hidden || Trap.swap:
          break;
      }
    }
    return out;
  }

  bool get swapped => traps.any((t) => t.kind == Trap.swap && t.floor == floor);

  /// One step with the keys [dir] (-1, 0 or 1) and [up].
  void step(int dir, bool up) {
    if (dead || won) return;
    time += dt;
    final want = (swapped ? -dir : dir) * speed;
    final rate = (ground ? 75 : 55) * dt;
    vx += (want - vx).clamp(-rate, rate);
    _buffer = up && !_held ? .1 : _buffer - dt;
    _held = up;
    _coyote = ground ? .08 : _coyote - dt;
    if (_buffer > 0 && _coyote > 0) {
      vy = -jump;
      ground = false;
      _buffer = _coyote = 0;
      events.add('jump');
    }
    if (vy > -6) _thrown = false;
    if (!up && !_thrown && vy < -6) vy += 95 * dt; // Letting go early makes a low jump.
    vy = min(17, vy + gravity * dt);

    final near = [...solids(floor - 1), ...solids(floor), ...solids(floor + 1)];
    x += vx * dt;
    if (x < pw / 2 || x > w - pw / 2) {
      x = x.clamp(pw / 2, w - pw / 2);
      vx = 0;
    }
    for (final s in near) {
      if (!body.hits(s)) continue;
      x = vx > 0 || (vx == 0 && x < (s.l + s.r) / 2) ? s.l - pw / 2 : s.r + pw / 2;
      vx = 0;
      _touch(s);
    }
    y += vy * dt;
    final was = ground, fall = vy;
    ground = false;
    for (final s in near) {
      if (!body.hits(s)) continue;
      if (vy >= 0) {
        y = s.t;
        ground = true;
        vy = 0;
      } else {
        y = s.b + ph + .001;
        vy = 0;
        events.add('bonk');
        _touch(s);
      }
    }
    if (ground && !was && fall > 5) events.add('land');

    final f = min(floors - 1, max(0, ((y - .02) / h).floor()));
    if (f != floor) {
      floor = f;
      arrived = 0;
    }
    if (ground || arrived > 0) arrived += dt;
    _run();
    if (!dead) {
      for (final (b, t) in killers(floor)) {
        if (body.hits(margin == 0 ? b : Box(b.l - margin, b.t - margin, b.r + margin, b.b + margin))) {
          dead = true;
          killer = t;
          events.add('dead');
          return;
        }
      }
    }
    if (floor == floors - 1) {
      if (doorT >= 0) doorT += dt;
      if (doorT < 0 && door != Door.plain && u > (door == Door.runs ? 9.7 : 9.6)) {
        doorT = 0;
        events.add('door');
      }
      if (body.hits(box(floor, doorU - .22, doorU + .22, doorUp + 1.1, doorUp + .1))) {
        won = true;
        events.add('won');
      }
    }
  }

  void _touch(Box s) {
    for (final t in traps) {
      if (t.kind != Trap.hidden || t.on || t.floor != floor) continue;
      final b = box(t.floor, t.a, t.b, t.c + .8, t.c);
      if ((b.l - s.l).abs() < .01 && (b.t - s.t).abs() < .01) t.t = 0;
    }
  }

  /// Sets the traps off and moves them.
  void _run() {
    final u = this.u, air = !ground && vy < 0;
    for (final t in traps) {
      if (t.on) {
        t.t += dt;
        if (t.kind == Trap.drop && dropBottom(t) <= 0 && t.t - dt < .05 + (h - slab) / 27) events.add('slam');
        if (t.kind == Trap.crumble && t.t >= t.c && t.t - dt < t.c) events.add('snap');
        continue;
      }
      if (t.floor != floor) continue;
      final go = switch (t.kind) {
        Trap.snap || Trap.pop || Trap.drop => u >= t.a - t.c,
        Trap.grow => air && u > t.a - 1.6 && u < t.b,
        Trap.slide => air && u > t.a - 2.6 && u < t.b + .4,
        Trap.ball || Trap.dart => u >= t.c,
        Trap.chase => u >= 1.9,
        Trap.crumble => arrived > 0,
        Trap.plate => ground && u > t.a - .28 && u < t.b + .28 && (y - base(floor)).abs() < .05,
        Trap.spring => ground && u > t.a && u < t.b,
        Trap.coin => body.hits(box(floor, t.a - .3, t.a + .3, t.c + .3, t.c - .3)),
        _ => false,
      };
      if (!go) continue;
      t.t = 0;
      if (t.kind == Trap.spring) {
        vy = -25;
        ground = false;
        _thrown = true;
      }
      if (t.kind != Trap.crumble) events.add(t.kind.name);
    }
  }

  /// Remaining way to the door as the player runs.
  double get _rest => (floors - 1 - floor) * 14 + (floor < floors - 1 ? w - u : (u - doorU).abs() + (y - base(floor)).abs() * .1);

  /// Keys for a run that reaches the door, one entry per step, or null.
  List<int>? solve({int limit = 9000}) {
    const chunk = 5;
    final root = _Node(copy(), null, 0);
    final open = <int, List<_Node>>{};
    var low = 0, count = 0;
    void push(_Node n) {
      final k = (n.world._rest * 4 + n.world.time * 5).round();
      (open[k] ??= []).add(n);
      if (k < low || count == 0) low = k;
      count++;
    }

    push(root);
    final seen = <int>{};
    for (var n = 0; n < limit && count > 0; n++) {
      while (open[low]?.isEmpty ?? true) low++;
      final node = open[low]!.removeLast();
      count--;
      for (final key in const [5, 3, 4, 2, 0, 1]) {
        final q = node.world.copy();
        for (var i = 0; i < chunk && !q.won && !q.dead; i++) q.step(key ~/ 2 - 1, key.isOdd);
        if (q.dead) continue;
        final next = _Node(q, node, key);
        if (q.won) {
          final keys = <int>[];
          for (_Node? m = next; m!.from != null; m = m.from) keys.insertAll(0, List.filled(chunk, m.key));
          return keys;
        }
        if (seen.add(q._mark(key.isOdd))) push(next);
      }
    }
    return null;
  }

  int _mark(bool up) {
    var m = Object.hash((x * 5).round(), (y * 5).round(), (vy / 2.5).round(), (vx / 3).round(), up, floor);
    for (final t in traps) {
      if (t.kind == Trap.crusher) {
        if (t.floor == floor) m = Object.hash(m, (time * 8).floor());
      } else if (t.on) {
        m = Object.hash(m, t.kind.index, t.a, min(12, (t.t * 8).floor()));
      }
    }
    return Object.hash(m, min(6, (doorT * 8).floor()));
  }

  // ---- Levels ----

  static (TrapWorld, List<int>) generate(Random r, double t, int level) {
    for (var attempt = 0;; attempt++) {
      final g = _try(r, attempt < 25 ? t : t * .5, level);
      g.margin = attempt < 60 ? .08 : 0;
      final keys = g.solve();
      g.margin = 0;
      if (keys != null) return (g, keys);
    }
  }

  static TrapWorld _try(Random r, double t, int level) {
    final floors = t < .1 ? 2 : (t < .72 ? 3 : 4);
    final traps = <T>[];
    final used = <int>{};
    for (var f = 0; f < floors; f++) {
      if (t > .3 && f > 0 && r.nextDouble() < .1 + .25 * t) traps.add(T(Trap.crumble, f, -9, 1.75, 1.35 - .4 * t));
      if (t > .34 && r.nextDouble() < .05 + .16 * t) traps.add(T(Trap.swap, f, 0, w));
      // Tricks by difficulty; one is not used twice in a level if possible.
      final most = (7 + t * 14).floor().clamp(7, tricks.length);
      final chase = t > .38 && r.nextDouble() < .1 + .1 * t;
      if (chase) traps.add(T(Trap.chase, f, 0, 0, 4.1 + .9 * t));
      final two = !chase && r.nextDouble() < (t - .12) * 1.5;
      for (final at in two ? [2.1, 6.1] : [3.2 + r.nextDouble() * 1.6]) {
        var k = r.nextInt(most);
        for (var i = 0; i < 12 && used.contains(k); i++) k = r.nextInt(most);
        used.add(k);
        traps.addAll(tricks[k](r, f, at, t));
      }
    }
    var door = Door.plain;
    if (level > 1 || t > .2) {
      final d = r.nextDouble();
      door = d < .22 ? Door.plain : (d < .5 ? Door.runs : (d < .75 ? Door.hops : Door.bites));
    }
    if (door == Door.bites) {
      // Spikes in front of the door; the door itself stays honest.
      traps.add(T(Trap.pop, floors - 1, 9.75, 10.45, .55));
    }
    return TrapWorld(floors, traps, door);
  }

  /// Each trick fills a place that is four wide, from easy to mean.
  static final tricks = <List<T> Function(Random r, int f, double o, double t)>[
    (r, f, o, t) => [T(Trap.snap, f, o + 1.3, o + 2.6 + .6 * t, .35)],
    (r, f, o, t) => [T(Trap.pop, f, o + 1.6, o + 2.4 + .5 * t, .6)],
    (r, f, o, t) => [T(Trap.pit, f, o + 1.3, o + 2.6 + .4 * t)],
    (r, f, o, t) => [T(Trap.drop, f, o + 1.3, o + 2.9, .75)],
    (r, f, o, t) => [T(Trap.grow, f, o + 1.0, o + 2.0, .9 + .4 * t)],
    (r, f, o, t) => [T(Trap.slide, f, o + 1.0, o + 1.7, 1.5)],
    (r, f, o, t) => [T(Trap.coin, f, o + 2, o + 2, 2.0), T(Trap.pop, f, o + 1.7, o + 2.3, .7)],
    (r, f, o, t) => [T(Trap.dart, f, 11.6, o - .4, o + .6, .42)],
    (r, f, o, t) => [T(Trap.spring, f, o + 1.6, o + 2.4)],
    (r, f, o, t) => [T(Trap.ball, f, 10.2, o - .6, o + .4)],
    (r, f, o, t) => [T(Trap.pit, f, o + 1.4, o + 2.5), T(Trap.hidden, f, o + .9, o + 2.0, 1.75)],
    (r, f, o, t) => [T(Trap.crusher, f, o + 1.2, o + 2.8, 2.0 - .5 * t, r.nextDouble() * 2)],
    (r, f, o, t) => [T(Trap.plate, f, o + 1.6, o + 2.4, 1.15)],
    (r, f, o, t) => [T(Trap.pit, f, o + 1.2, o + 2.2), T(Trap.pop, f, o + 2.3, o + 3.0, 1.0)],
    (r, f, o, t) => [T(Trap.snap, f, o + .7, o + 1.7, .3), T(Trap.drop, f, o + 2.5, o + 3.5, .8)],
    (r, f, o, t) => [T(Trap.crusher, f, o + .7, o + 1.7, 1.9, r.nextDouble() * 2), T(Trap.crusher, f, o + 2.3, o + 3.3, 1.9, r.nextDouble() * 2)],
    (r, f, o, t) => [T(Trap.slide, f, o + .6, o + 1.2, 1.7), T(Trap.dart, f, 11.6, o - .4, o + .3, 1.7)],
    (r, f, o, t) => [T(Trap.plate, f, o + 1.6, o + 2.4, 1.3), T(Trap.coin, f, o + 2, o + 2, 1.9)],
    (r, f, o, t) => [T(Trap.pop, f, o + .8, o + 1.4, .5), T(Trap.pop, f, o + 2.5, o + 3.1, .5)],
  ];
}

extension on T {
  /// Speed of a ball.
  double get c2 => 5.0;
}

class _Node {
  _Node(this.world, this.from, this.key);
  final TrapWorld world;
  final _Node? from;
  final int key;
}
