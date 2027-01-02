import 'dart:math';
import '../core/level.dart';
import 'physics.dart';

/// Wild Wheels without its looks: the vehicles, the parts a track is built of
/// and one ride over it. y points down, the road lies around y = 0.

/// How a part is drawn: a flat outline pulled from depth [z0] to [z1].
class Block {
  const Block(this.pts, this.z0, this.z1, this.color);
  final List<P> pts;
  final double z0, z1;
  final int color;

  /// A picture on the near side, like a window.
  bool get flat => z0 == z1;
}

class Look {
  Look(this.kind, {this.blocks = const [], this.color = 0, this.z0 = 0, this.z1 = roadWidth, this.size = 0});

  /// ground, plank, crate, ball, tile, bar, wheel, car, boulder, head ...
  final String kind;
  List<Block> blocks;
  final int color;
  final double z0, z1, size;
}

/// The road reaches from depth 0 (near) to this.
const roadWidth = 3.2;

List<P> _r(double x0, double y0, double x1, double y1) => [(x0, y0), (x1, y0), (x1, y1), (x0, y1)];
Block _b(double x0, double y0, double x1, double y1, int color, [double z0 = .55, double z1 = 2.65]) => Block(_r(x0, y0, x1, y1), z0, z1, color);

class CarSpec {
  const CarSpec(this.name, this.blocks, this.hull, this.roof, this.wheels, this.driver, this.head,
      {this.power = 9, this.speed = 8.5, this.low = .12, this.cargo = 0, this.trailer = false, this.spring = 4, this.density = 1.1});
  final String name;
  final List<Block> Function() blocks;

  /// Solid parts, and the part that must not hit anything: (x0, y0, x1, y1).
  final List<(double, double, double, double)> hull;
  final (double, double, double, double) roof;

  /// Middle and radius of every wheel.
  final List<(double, double, double)> wheels;
  final int driver; // Which animal sits in it.
  final (double, double, double) head;
  final double power, speed, low, spring, density;
  final int cargo;
  final bool trailer;

  double get left => min(hull.map((h) => h.$1).reduce(min), wheels.map((w) => w.$1 - w.$3).reduce(min));
  double get right => max(hull.map((h) => h.$3).reduce(max), wheels.map((w) => w.$1 + w.$3).reduce(max));
  double get bottom => wheels.map((w) => w.$2 + w.$3).reduce(max);
  double get height => bottom - roof.$2;
  double get length => right - left + (trailer ? 2.6 : 0);
  double get wheel => wheels.map((w) => w.$3).reduce(min);
}

const _dark = 0xFF2B2F4A, _steel = 0xFFD9DEEA, _glass = 0xFF8FE3FF, _lamp = 0xFFFFF2A8, _tail = 0xFFFF4D4D;

final cars = <CarSpec>[
  CarSpec('Pickup', () => [
        _b(-1.3, -.1, 1.35, .3, 0xFFFF4B4B), _b(-1.38, .16, -1.2, .34, _steel, .5, 2.7), _b(1.28, .14, 1.46, .34, _steel, .5, 2.7), //
        _b(-1.3, -.42, -1.16, -.1, 0xFFE03A3A), _b(-1.3, -.38, -.22, -.1, 0xFFE03A3A, .55, .72), _b(-1.3, -.38, -.22, -.1, 0xFFE03A3A, 2.48, 2.65), //
        Block(const [(-.2, -.1), (-.12, -.86), (.5, -.86), (.78, -.1)], .68, 2.52, 0xFFFF6B5E), _b(.62, -.2, 1.35, -.1, 0xFFFF6B5E), //
        Block(const [(-.02, -.22), (.03, -.74), (.44, -.74), (.63, -.22)], .68, .68, _glass), _b(1.24, -.04, 1.35, .1, _lamp, .5, .5), _b(-1.3, -.04, -1.2, .1, _tail, .5, .5),
      ], const [(-1.3, -.1, 1.35, .3), (-1.3, -.38, -1.16, -.1)], const (-.16, -.88, .56, -.1), const [(-.85, .38, .4), (.88, .38, .4)], 1, const (.22, -.5, .2)),
  CarSpec('Mini', () => [
        _b(-.85, -.15, .9, .22, 0xFFFFC21F), Block(const [(-.72, -.15), (-.5, -.78), (.34, -.78), (.6, -.15)], .7, 2.5, 0xFFFFD65A), //
        _b(-.56, -.86, .4, -.78, 0xFFFFFFFF, .64, 2.56), Block(const [(-.54, -.22), (-.38, -.68), (-.1, -.68), (-.1, -.22)], .7, .7, _glass), //
        Block(const [(.0, -.22), (.0, -.68), (.28, -.68), (.45, -.22)], .7, .7, _glass), _b(.8, -.08, .9, .06, _lamp, .5, .5), _b(-.85, -.08, -.76, .06, _tail, .5, .5), _b(-.94, .1, .98, .24, 0xFFF29A00, .5, 2.7),
      ], const [(-.9, -.15, .95, .22)], const (-.56, -.86, .42, -.15), const [(-.56, .28, .32), (.6, .28, .32)], 4, const (.16, -.44, .18), power: 6.5, speed: 8.2),
  CarSpec('Big Foot', () => [
        _b(-1.15, -.2, 1.2, .2, 0xFF2D7FF0), _b(-.95, .2, .95, .34, _dark, .9, 2.3), Block(const [(-.5, -.2), (-.4, -.84), (.26, -.84), (.5, -.2)], .72, 2.48, 0xFF5B9DFF), //
        Block(const [(-.32, -.28), (-.26, -.74), (.2, -.74), (.35, -.28)], .72, .72, _glass), _b(-1.15, -.52, -.55, -.2, 0xFF1E62C4), _b(1.1, -.12, 1.2, .04, _lamp, .5, .5), //
        Block(const [(-.9, 0), (-.4, -.12), (.9, 0), (.3, .1)], .55, .55, 0xFFFFD23F), _b(-.3, -.98, .12, -.84, _lamp, 1.0, 2.2),
      ], const [(-1.15, -.2, 1.2, .2), (-1.15, -.52, -.55, -.2)], const (-.42, -.98, .32, -.2), const [(-.86, .48, .66), (.88, .48, .66)], 2, const (.02, -.48, .2),
      power: 15, speed: 8.5, low: .3, spring: 2.8),
  CarSpec('Bus', () => [
        _b(-2.0, -.95, 2.0, .3, 0xFFFF8A1F), _b(-2.0, -.16, 2.0, -.02, 0xFFFFFFFF, .53, .53), _b(-1.9, -1.04, 1.8, -.95, 0xFFFFB45C, .65, 2.55), //
        for (var i = 0; i < 5; i++) _b(-1.84 + i * .68, -.8, -1.3 + i * .68, -.3, _glass, .55, .55), _b(1.62, -.8, 1.96, -.3, _glass, .55, .55), //
        _b(1.9, .0, 2.0, .16, _lamp, .5, .5), _b(-2.0, .0, -1.9, .16, _tail, .5, .5), _b(-2.08, .16, 2.08, .32, _dark, .5, 2.7),
      ], const [(-2.0, -.9, 2.0, .3)], const (-1.9, -1.04, 1.8, -.9), const [(-1.3, .38, .38), (1.3, .38, .38)], 7, const (1.72, -.5, .2), power: 17, speed: 8, low: .42, density: .6),
  CarSpec('Tractor', () => [
        _b(-.3, -.25, 1.15, .2, 0xFF29B765), Block(const [(-.75, .1), (-.75, -.35), (-.2, -.35), (-.1, .1)], .8, 2.4, 0xFF1F9A52), _b(-.72, -1.14, .1, -1.04, 0xFFFFD23F, .7, 2.5), //
        _b(-.7, -1.04, -.62, -.3, _dark, .74, .84), _b(-.0, -1.04, .08, -.25, _dark, .74, .84), _b(-.7, -1.04, -.62, -.3, _dark, 2.36, 2.46), _b(-.0, -1.04, .08, -.25, _dark, 2.36, 2.46), //
        _b(.72, -.62, .84, -.25, _dark, 1.5, 1.7), _b(1.06, -.18, 1.15, .0, _lamp, .5, .5), _b(.25, -.14, .95, .06, 0xFF1F9A52, .55, .55),
      ], const [(-.75, -.3, 1.15, .2)], const (-.74, -1.14, .12, -.3), const [(-.48, .16, .68), (.84, .44, .4)], 0, const (-.3, -.62, .24), power: 13, speed: 7.2, low: .3),
  CarSpec('Hauler', () => [
        _b(-1.75, -.05, 1.5, .25, 0xFF8A4DE3), _b(-1.75, -.5, -1.62, -.05, 0xFF6E35C7), _b(.3, -.5, .42, -.05, 0xFF6E35C7), //
        _b(-1.75, -.3, .42, -.05, 0xFFA06BF0, .55, .66), _b(-1.75, -.3, .42, -.05, 0xFFA06BF0, 2.54, 2.65), //
        Block(const [(.46, -.05), (.46, -.92), (1.06, -.92), (1.42, -.3), (1.5, -.05)], .65, 2.55, 0xFFB98BFF), Block(const [(.6, -.34), (.6, -.8), (1.0, -.8), (1.24, -.34)], .65, .65, _glass), //
        _b(1.4, .0, 1.5, .14, _lamp, .5, .5), _b(-1.75, .0, -1.65, .14, _tail, .5, .5),
      ], const [(-1.75, -.05, 1.5, .25), (-1.75, -.5, -1.62, -.05), (.3, -.5, .42, -.05)], const (.46, -.94, 1.1, -.05), const [(-1.15, .36, .37), (1.0, .36, .37)], 3, const (.84, -.54, .19),
      power: 11, speed: 7.5, low: .15, cargo: 3),
  CarSpec('Camper', () => [
        _b(-.95, -.12, 1.05, .26, 0xFF17B6A4), Block(const [(-.6, -.12), (-.5, -.8), (.3, -.8), (.62, -.12)], .68, 2.52, 0xFF45D6C5), //
        Block(const [(-.42, -.22), (-.36, -.7), (.24, -.7), (.44, -.22)], .68, .68, _glass), _b(.96, -.04, 1.05, .1, _lamp, .5, .5), _b(-1.02, .12, 1.12, .28, 0xFF0B7F74, .5, 2.7),
      ], const [(-.95, -.12, 1.05, .26)], const (-.5, -.82, .32, -.12), const [(-.6, .34, .36), (.68, .34, .36)], 5, const (.02, -.44, .19), power: 10, speed: 8, trailer: true),
  CarSpec('Dune Cat', () => [
        Block(const [(-1.0, .2), (-.9, -.1), (.5, -.16), (1.15, .06), (1.15, .2)], .75, 2.45, 0xFFFF5CA8), _b(-.7, -.78, -.6, -.1, _steel, .78, .9), _b(-.7, -.78, -.6, -.1, _steel, 2.3, 2.42), //
        Block(const [(.3, -.14), (.06, -.78), (.16, -.78), (.42, -.14)], .78, .9, _steel), Block(const [(.3, -.14), (.06, -.78), (.16, -.78), (.42, -.14)], 2.3, 2.42, _steel), _b(-.7, -.86, .18, -.78, _steel, .78, 2.42), //
        _b(1.06, -.02, 1.15, .12, _lamp, .7, .7), _b(-1.16, -.34, -.84, .04, _dark, 1.1, 2.1),
      ], const [(-1.0, -.12, 1.15, .2)], const (-.68, -.86, .2, -.12), const [(-.78, .3, .46), (.86, .36, .4)], 6, const (-.2, -.42, .22), power: 11, speed: 10, low: .2, spring: 3),
];

/// Names of the parts, in the order in which the easy mode shows them.
const parts = [
  'hills', 'gap', 'crates', 'bridge', 'bumps', 'seesaw', 'valley', 'rollers', 'climb', 'balls', 'domino', 'lift', //
  'stairs', 'belt', 'drop', 'tiles', 'flap', 'mill', 'boulder', 'ice', 'drum', 'hammer', 'moon', 'ferry', 'tunnel', 'tramp',
];
const titles = {
  'hills': 'Rolling Hills', 'gap': 'Mind the Gap', 'crates': 'Crate Crash', 'bridge': 'Rope Bridge', 'bumps': 'Bumpy Ride', 'seesaw': 'Seesaw', //
  'valley': 'Half Pipe', 'rollers': 'Roller Deck', 'climb': 'Steep Climb', 'balls': 'Ball Pit', 'domino': 'Push the Wall', 'lift': 'Going Up', //
  'stairs': 'Stair Master', 'belt': 'Conveyor', 'drop': 'Big Drop', 'tiles': 'Falling Floor', 'flap': 'Swing Doors', 'mill': 'Windmill', //
  'boulder': 'Rolling Rock', 'ice': 'Black Ice', 'drum': 'Giant Drum', 'hammer': 'Hammer Time', 'moon': 'Moon Jump', 'ferry': 'Ferry', //
  'tunnel': 'Low Tunnel', 'tramp': 'Trampoline',
};

/// Builds a track from left to right; [x], [y] is the end of the road so far.
class Track {
  Track(this.car, this.rng, this.ride);
  final CarSpec car;
  final Random rng;
  final Ride ride;
  double x = -7, y = 0;
  final _line = <P>[(-7, 0)];
  double _mu = .9;
  String _kind = 'ground';

  double r(double a, double b) => a + (b - a) * rng.nextDouble();

  void to(double dx, double dy) {
    x += dx;
    y += dy;
    _line.add((x, y));
  }

  void flat(double l) => to(l, 0);

  /// A smooth change of height.
  void ease(double l, double h) {
    final n = max(4, (l / .55).round()), y0 = y;
    for (var i = 1; i <= n; i++) {
      x += l / n;
      y = y0 + h * (1 - cos(pi * i / n)) / 2;
      _line.add((x, y));
    }
  }

  /// Ends this piece of ground. The next one starts at the new place.
  void cut({double gap = 0, double rise = 0, double? mu, String? kind}) {
    if (_line.length > 1) _ground();
    x += gap;
    y += rise;
    _mu = mu ?? .9;
    _kind = kind ?? 'ground';
    _line
      ..clear()
      ..add((x, y));
  }

  void _ground() {
    final n = _line.length, look = Look(_kind), shapes = <Shape>[];
    P dir(P a, P b) {
      final dx = b.$1 - a.$1, dy = b.$2 - a.$2, l = sqrt(dx * dx + dy * dy);
      return (dx / l, dy / l);
    }

    for (var i = 0; i + 1 < n; i++) {
      final a = _line[i], b = _line[i + 1];
      final s = Shape.poly([a, b, (b.$1, b.$2 + 1.6), (a.$1, a.$2 + 1.6)]);
      if (i > 0) s.before = dir(a, _line[i - 1]);
      if (i + 2 < n) s.after = dir(b, _line[i + 2]);
      shapes.add(s);
    }
    ride.grounds.add([..._line]);
    ride.kinds.add(_kind);
    // One body for every few pieces, so that far ones are skipped quickly.
    for (var i = 0; i < shapes.length; i += 4) {
      ride.world.add(Body(0, 0, shapes.sublist(i, min(shapes.length, i + 4)), fixed: true, mu: _mu, look: look));
    }
    ride.low = max(ride.low, _line.map((p) => p.$2).reduce(max));
  }

  Body box(double cx, double cy, double w, double h, String kind, {double density = .3, bool fixed = false, double mu = .7, double a = 0, int color = 0, double z0 = .2, double z1 = 3.0, double bounce = 0, int group = 0}) =>
      ride.world.add(Body(cx, cy, [Shape.box(0, 0, w, h)],
          density: density, fixed: fixed, mu: mu, a: a, bounce: bounce, group: group, look: Look(kind, color: color, z0: z0, z1: z1, blocks: [Block(_r(-w / 2, -h / 2, w / 2, h / 2), z0, z1, color)])));
  Body ball(double cx, double cy, double rad, String kind, {double density = .3, int color = 0, double z0 = 1.0, double z1 = 2.2, double mu = .6, bool fixed = false}) =>
      ride.world.add(Body(cx, cy, [Shape.circle(0, 0, rad)], density: density, mu: mu, fixed: fixed, look: Look(kind, color: color, size: rad, z0: z0, z1: z1)));

  /// Something that follows a path of its own: gives its place at time t.
  void moves(Body b, (double, double, double) Function(double t) path) => ride.movers.add((b, path));

  void part(String id, double t) {
    final wheel = car.wheel, len = car.length;
    switch (id) {
      case 'hills':
        for (var i = 0; i < 2 + (t * 2).round(); i++) {
          final l = r(2.6, 3.6), h = r(.7, 1.1) + t * .7;
          ease(l, -h);
          ease(l * .9, h * r(.8, 1.2));
        }
      case 'gap':
        for (var i = 0; i < 1 + (t * 1.6).round(); i++) {
          flat(2.5);
          to(1.0, -.12);
          to(1.0, -.3);
          to(.8, -.36);
          cut(gap: 1.6 + t * 1.5 + r(0, .4), rise: .35 + t * .3);
          to(1.2, .28);
          to(1.6, .15);
          flat(2.5);
        }
      case 'bumps':
        final h = min(.26, wheel * (.38 + t * .25));
        for (var i = 0; i < 5 + (t * 5).round(); i++) {
          flat(r(.5, .9 - t * .2));
          to(.25, -h);
          to(.3, 0);
          to(.25, h);
        }
        flat(1);
      case 'climb':
        final h = 2.6 + t * 2.6;
        ease(h * (1.9 - t * .35), -h);
        flat(2);
        ease(h * 2.0, h * .9);
      case 'valley':
        final h = 2.2 + t * 1.3;
        ease(h * 1.75, h);
        ease(h * 1.75, -h * (.95 + t * .1));
      case 'seesaw':
        for (var i = 0; i < 1 + (t * 1.4).round(); i++) {
          final l = max(5.6, len + 2.4);
          ride.world.add(Body(x + l / 2 + .2, y + 1.35, [Shape.poly(const [(0, -1.0), (.5, 1.2), (-.5, 1.2)])], fixed: true, look: Look('prop', z0: 1, z1: 2.2, blocks: const [Block([(0, -1.0), (.5, 1.2), (-.5, 1.2)], 1, 2.2, 0xFF5B6B8C)])));
          final sx = x + l / 2 + .2, sy = y + .3;
          cut(gap: l + .4, rise: -.15 - t * .5);
          final b = box(sx, sy, l, .24, 'plank', density: .9, mu: .9, color: 0xFFFFB84D, z0: .1, z1: 3.1);
          final base = box(sx, sy + 2, .4, .4, 'none', fixed: true, group: 9);
          ride.world.add(Hinge(base, b, sx, sy, lo: -.3 - t * .1, hi: .3 + t * .1));
          flat(3);
        }
      case 'bridge':
        final n = 7 + (t * 5).round(), w = .82, sag = .22 + t * .2, x0 = x, y0 = y;
        cut(gap: n * w * .985, rise: 0);
        final a = box(x0 - .1, y0 + .6, .2, .2, 'none', fixed: true, group: 9), e = box(x + .1, y + .6, .2, .2, 'none', fixed: true, group: 9);
        Body last = a;
        for (var i = 0; i < n; i++) {
          final u = (i + .5) / n, px = x0 + (x - x0) * u, py = y0 + .11 + sin(u * pi) * sag * 2;
          final b = box(px, py, w * .97, .2, 'plank', density: 1.0, mu: 1, color: i.isEven ? 0xFFE8A657 : 0xFFD48F42, z0: .2, z1: 3.0, group: 8);
          final jx = x0 + (x - x0) * i / n;
          ride.world.add(Hinge(last, b, jx, y0 + .11 + sin(i / n * pi) * sag * 2));
          last = b;
        }
        ride.world.add(Hinge(last, e, x, y + .11));
        ride.ropes.add((x0, y0, x, y));
        flat(1);
      case 'crates':
        flat(3);
        const colors = [0xFFFFC23D, 0xFFFF7A59, 0xFF4FC3F7, 0xFF9BE15D, 0xFFC792FF];
        final cols = 1 + (t * 1.5).round(), rows = 3 + (t * 2).round(), s = .72;
        for (var i = 0; i < cols; i++) {
          for (var j = 0; j < rows; j++) box(x + i * (s + .02), y - s / 2 - j * s, s, s, 'crate', density: .16, color: colors[(i + j * 2) % 5], z0: .5, z1: 2.7);
        }
        flat(cols * s + 7);
      case 'rollers':
        final n = 4 + (t * 3).round(), rad = .5;
        final x0 = x, y0 = y;
        cut(gap: n * (rad * 2 + .12) + .12);
        for (var i = 0; i < n; i++) {
          final cx = x0 + .12 + rad + i * (rad * 2 + .12), cy = y0 + rad + .02;
          final b = ball(cx, cy, rad, 'roller', density: .35, color: i.isEven ? 0xFFFF6B8B : 0xFFFFFFFF, z0: .2, z1: 3.0, mu: .9);
          ride.world.add(Hinge(box(cx, cy + 3, .2, .2, 'none', fixed: true, group: 9), b, cx, cy, torque: .25));
        }
        flat(2);
      case 'balls':
        final w = 5.0 + t * 2.5, d = .55 + t * .2;
        to(.9, d);
        flat(w);
        to(1.3, -d);
        const colors = [0xFFFF5C93, 0xFFFFC23D, 0xFF4FC3F7, 0xFF7BD957, 0xFFB388FF];
        for (var i = 0; i < 9 + (t * 8).round(); i++) {
          ball(x - 1.5 - w + (i % 9 + .5) * w / 9, y + d - .3 - (i ~/ 9) * .6, .27, 'ball', density: .18, color: colors[i % 5], z0: .9 + (i % 3) * .35, z1: 1.3 + (i % 3) * .35);
        }
        flat(1);
      case 'domino':
        final g = 2.0 + min(t, .7) * .9;
        flat(4);
        final h = g + 1.5;
        box(x - .5, y - h / 2, .3, h, 'slab', density: .28, mu: .9, color: 0xFFFF9F43, z0: .3, z1: 2.9);
        cut(gap: g, rise: .28);
        flat(4);
      case 'lift':
        final h = 1.8 + t * 1.6, w = len + 1.3;
        flat(1);
        final b = box(x + w / 2 + .15, y + .18, w, .36, 'lift', fixed: true, mu: 1, color: 0xFF4D7CFF, z0: .1, z1: 3.1), y0 = y + .18, bx = b.x;
        final period = 7.0 - t;
        // Waits below, rises, waits above and comes down again.
        moves(b, (s) {
          final u = (s / period) % 1;
          final k = u < .3 ? 0.0 : (u < .5 ? (1 - cos((u - .3) / .2 * pi)) / 2 : (u < .8 ? 1.0 : (1 + cos((u - .8) / .2 * pi)) / 2));
          return (bx, y0 - h * k, 0);
        });
        cut(gap: w + .3, rise: -h);
        flat(4);
      case 'ferry':
        final w = len + 1.2, g = w + 3.0 + t * 2.0, x0 = x, period = 7.5 - t;
        final b = box(x0 + w / 2 + .1, y + .18, w, .36, 'lift', fixed: true, mu: 1, color: 0xFF12B886, z0: .1, z1: 3.1), by = b.y;
        moves(b, (s) {
          final u = (s / period) % 1;
          final k = u < .25 ? 0.0 : (u < .5 ? (1 - cos((u - .25) / .25 * pi)) / 2 : (u < .75 ? 1.0 : (1 + cos((u - .75) / .25 * pi)) / 2));
          return (x0 + w / 2 + .1 + (g - w - .2) * k, by, 0);
        });
        cut(gap: g);
        flat(3);
      case 'stairs':
        final n = 4 + (t * 3).round(), rise = min(.34, wheel * (.42 + t * .22));
        for (var i = 0; i < n; i++) {
          to(.04, -rise);
          flat(.95);
        }
        flat(1);
        for (var i = 0; i < n; i++) {
          to(.04, rise);
          flat(.8);
        }
        flat(1);
      case 'belt':
        final v = 2.5 + t * 2.5;
        for (var i = 0; i < 2; i++) {
          final l = 4.5, b = box(x + l / 2, y + .2, l, .4, 'belt', fixed: true, mu: .9, color: i.isEven ? 0xFF5B6B8C : 0xFF7A5BD6, z0: .1, z1: 3.1);
          b.belt = i.isEven ? -v : v;
          cut(gap: l, rise: 0);
          flat(1.5);
        }
      case 'drop':
        final h = 1.7 + t * 1.3;
        flat(2);
        cut(gap: .5, rise: h);
        x -= .5;
        _line
          ..clear()
          ..add((x, y));
        flat(1.2);
        ease(4, .9);
        flat(2);
      case 'tiles':
        final n = 6 + (t * 4).round();
        final x0 = x, y0 = y;
        cut(gap: n * 1.05);
        for (var i = 0; i < n; i++) {
          final b = box(x0 + (i + .5) * 1.05, y0 + .17, 1.0, .34, 'tile', density: .8, mu: 1, color: i.isEven ? 0xFFFF6B6B : 0xFFFFD166, z0: .15, z1: 3.05);
          ride.loose(b, .55 - t * .2);
        }
        flat(2.5);
      case 'flap':
        flat(1.5);
        for (var i = 0; i < 1 + (t * 1.6).round(); i++) {
          final h = car.height + .75;
          final post = box(x, y - h - .1, .5, .3, 'beam', fixed: true, group: 9, color: 0xFF5B6B8C, z0: -.1, z1: 3.3);
          final b = box(x, y - h / 2 + .02, .2, h - .3, 'slab', density: .12, mu: .2, color: i.isEven ? 0xFFFF5C93 : 0xFF4FC3F7, z0: .2, z1: 3.0, group: 9);
          ride.world.add(Hinge(post, b, x, y - h));
          ride.posts.add((x, y, y - h));
          flat(3.2);
        }
      case 'mill':
        flat(3);
        final c = car.height + 1.55, arm = car.height + 1.2;
        final cx = x, cy = y - c, w = 1.0 + t * .5;
        final b = ride.world.add(Body(cx, cy, [Shape.box(0, 0, arm * 2, .34), Shape.box(0, 0, .34, arm * 2)], fixed: true, mu: .3,
            look: Look('mill', size: arm, blocks: [Block(_r(-arm, -.17, arm, .17), .5, 2.7, 0xFFFF6B6B), Block(_r(-.17, -arm, .17, arm), .5, 2.7, 0xFFFFFFFF)])));
        moves(b, (s) => (cx, cy, -w * s));
        ride.posts.add((cx, y, cy));
        flat(4);
      case 'hammer':
        for (var i = 0; i < 1 + (t * 1.5).round(); i++) {
          flat(3);
          final l = 3.1, px = x, py = y - l - .62, off = i * 1.3, rate = 1.7 + t * .5;
          final b = ride.world.add(Body(px, py, [Shape.box(0, l / 2, .16, l), Shape.box(0, l, 1.1, .8)], fixed: true, mu: .3,
              look: Look('hammer', blocks: [Block(_r(-.08, 0, .08, l), 1.4, 1.8, 0xFFB98B5E), Block(_r(-.55, l - .4, .55, l + .4), .7, 2.5, 0xFF5B6B8C), Block(_r(-.55, l - .1, .55, l + .1), .7, .7, 0xFFFFD166)])));
          moves(b, (s) => (px, py, sin(s * rate + off) * 1.25));
          ride.posts.add((px, y, py));
          flat(2.5);
        }
      case 'boulder':
        flat(3);
        final at = x;
        ease(1, .2);
        for (var i = 0; i < 4; i++) {
          to(3.2, .75 + t * .25);
          to(.35, -.06);
        }
        flat(4);
        final b = ball(at - 7.5, y - 9 - 4, 1.05, 'boulder', density: .5, color: 0xFF9AA3B5, z0: .5, z1: 2.7, mu: .9);
        ride.later(b, at + 3.4, at - 2.6);
      case 'ice':
        flat(1);
        cut(mu: .035, kind: 'ice');
        final h = .9 + t * .7;
        flat(1.5);
        ease(5.0, -h);
        ease(4.5, h * .6);
        flat(1);
        cut();
        flat(3);
      case 'drum':
        final rad = 2.3, g = 3.9, sink = rad - .95, w = (rng.nextBool() ? 1 : -1) * (.35 + t * .5);
        final cx = x + g / 2, cy = y + sink;
        final b = ball(cx, cy, rad, 'drum', color: 0xFFFFB84D, z0: .2, z1: 3.0, mu: 1, fixed: true);
        moves(b, (s) => (cx, cy, w * s));
        cut(gap: g);
        flat(3);
      case 'moon':
        ride.world.gravity = 6.5;
        for (var i = 0; i < 2; i++) {
          flat(2.5);
          to(1.0, -.14);
          to(1.0, -.34);
          to(.8, -.4);
          cut(gap: 4.2 + t * 2, rise: .4, kind: 'moon');
          to(1.6, .3);
          flat(3);
        }
      case 'tunnel':
        flat(1.5);
        final h = car.height + .62 - t * .1, l = 7.0 + t * 4, x0 = x;
        box(x0 + l / 2, y - h - 1.0, l, 2.0, 'roof', fixed: true, mu: .1, color: 0xFF7A6BD6, z0: 0, z1: roadWidth);
        final k = (l / 2.2).floor(), step = l / k;
        for (var i = 0; i < k; i++) {
          ease(step / 2, -.16 - t * .05);
          ease(step / 2, .16 + t * .05);
        }
        flat(2);
      case 'tramp':
        flat(1.5);
        cut(gap: .3, rise: 1.5 + t * .5);
        final l = 4.6;
        box(x + l / 2, y + .2, l, .4, 'tramp', fixed: true, mu: .9, bounce: .62 + t * .12, color: 0xFFFF5C93, z0: .1, z1: 3.1);
        cut(gap: l, rise: .15);
        flat(4);
    }
  }
}

enum RideState { going, won, crashed }

/// One try at one level.
class Ride {
  Ride(this.level, this.mode, this.t, this.seed) {
    final rng = Random(seed);
    final main = (level - 1 + mode * 7) % parts.length;
    final id = parts[main];
    // The first rides use the pickup; then every vehicle has its turn.
    var n = level < 3 && mode == 0 ? 0 : (level * 3 + mode * 2 + seed % 3) % cars.length;
    if ((id == 'domino' || id == 'tunnel') && cars[n].trailer) n = 0;
    carIndex = n;
    car = cars[carIndex];
    title = titles[id]!;
    final track = Track(car, rng, this);
    track.flat(7 + car.right + 2.5);
    // The part that names the level, others between, and the same once more, harder.
    final pool = parts.sublist(0, min(parts.length, 8 + level + mode * 8)).where((p) => p != id && p != 'moon' && !(car.trailer && (p == 'domino' || p == 'tunnel'))).toList()..shuffle(rng);
    final list = [(id, t), for (var i = 0; i < 1 + (t * 2.2).round(); i++) (pool[i], t * .85), if (id != 'boulder') (id, min(1.0, t + .12))];
    for (final (p, k) in list) {
      track.part(p, k);
      track.flat(2.6);
    }
    track.flat(1.5);
    finish = track.x;
    finishY = track.y;
    track.flat(12);
    track.cut();
    _park();
  }

  /// The checked track of this level. After the last one they come again.
  factory Ride.of(int mode, int level) {
    final n = salts[mode].length, l = level <= n ? level : n ~/ 3 + 1 + (level - n - 1) % (n - n ~/ 3);
    return Ride(l, mode, LevelSpec('wheels', Difficulty.values[mode], l).t, wheelSeed(l, mode, int.parse(salts[mode][l - 1], radix: 36)));
  }

  /// A jump that stands still, for the picture on the menu.
  Ride.still()
      : level = 1,
        mode = 0,
        t = 0,
        seed = 1 {
    carIndex = 0;
    car = cars[0];
    title = '';
    finish = 99;
    finishY = 0;
    final k = Track(car, Random(1), this)..flat(6.4);
    for (final (x, y) in const [(.7, -.1), (.7, -.25), (.6, -.35)]) k.to(x, y);
    k
      ..cut(gap: 2.3, rise: .55)
      ..flat(12)
      ..cut();
    _park();
    const a = -.24, dx = 1.75, dy = -1.55;
    final c = cos(a), s = sin(a), ox = body.x, oy = body.y;
    for (final b in [body, ...wheels]) {
      final x = b.x - ox, y = b.y - oy;
      b
        ..x = ox + dx + x * c - y * s
        ..y = oy + dy + x * s + y * c
        ..a = a
        ..refresh();
    }
  }

  final int level, mode, seed;
  final double t;
  late final int carIndex;
  late final CarSpec car;
  late final String title;
  final world = World();

  // For the drawing.
  final grounds = <List<P>>[];
  final kinds = <String>[];
  final ropes = <(double, double, double, double)>[];
  final posts = <(double, double, double)>[];

  final movers = <(Body, (double, double, double) Function(double))>[];
  final _loose = <(Body, double, double, double)>[]; // Falls some time after it was touched.
  final _touchedAt = <Body, double>{};
  final _later = <(Body, double, double)>[];
  late double finish, finishY;
  double low = 0;

  late Body body;
  Body? trailer;
  final wheels = <Body>[];
  final axles = <Axle>[];
  final cargo = <Body>[];
  double time = 0, gas = 0, _hurt = 0, _flip = 0, _home = 0;

  /// Wheels on the ground now, and how long all were in the air.
  int grip = 0;
  double air = 0;
  double bump = 0; // The hardest hit of this step.
  RideState state = RideState.going;
  String why = '';
  double shiftX = 0, shiftY = 0;

  void loose(Body b, double wait) {
    _loose.add((b, wait, b.im, b.ii));
    b.im = b.ii = 0;
  }

  void later(Body b, double at, double x) {
    _later.add((b, at, x));
    b
      ..pull = 0
      ..im = 0
      ..y = -999 // Nobody sees it before.
      ..refresh();
  }

  void _park() {
    final y = -car.bottom - .02;
    // The balance point sits low, so that the vehicle likes to stay upright.
    var m = 0.0, mx = 0.0, my = 0.0;
    for (final (x0, y0, x1, y1) in car.hull) {
      final s = (x1 - x0) * (y1 - y0);
      m += s;
      mx += s * (x0 + x1) / 2;
      my += s * (y0 + y1) / 2;
    }
    shiftX = mx / m;
    shiftY = my / m + car.low;
    Shape part((double, double, double, double) h, bool roof) =>
        Shape.box((h.$1 + h.$3) / 2 - shiftX, (h.$2 + h.$4) / 2 - shiftY, h.$3 - h.$1, h.$4 - h.$2, fragile: roof);
    body = world.add(Body(shiftX, y + shiftY, [for (final h in car.hull) part(h, false), part(car.roof, true)],
        density: car.density, mu: .35, group: 1, look: Look('car', blocks: [for (final b in car.blocks()) Block([for (final (px, py) in b.pts) (px - shiftX, py - shiftY)], b.z0, b.z1, b.color)])));
    for (final (wx, wy, r) in car.wheels) _wheel(body, wx, y + wy, r);
    if (car.trailer) {
      const x = -2.25;
      final b = trailer = world.add(Body(x, y - .1, [Shape.box(0, 0, 1.7, .62)],
          density: .35, mu: .4, group: 1, look: Look('car', blocks: [_b(-.85, -.4, .85, .31, 0xFFFFF1D6), _b(-.85, -.02, .85, .12, 0xFF17B6A4, .54, .54), _b(-.55, -.3, .0, -.06, _glass, .54, .54), _b(.2, -.32, .55, .28, 0xFFFFC23D, .54, .54), _b(.85, .12, 1.3, .22, _dark, 1.45, 1.75)])));
      _wheel(b, x - .05, y + .36, .34, drive: false);
      world.add(Hinge(body, b, -1.0, y + .18, lo: -.5, hi: .5));
    }
    for (var i = 0; i < car.cargo; i++) {
      cargo.add(world.add(Body(-1.3 + i * .52, y - .3, [Shape.circle(0, 0, .245)], density: .5, mu: .9, look: Look('melon', size: .245, z0: 1.35, z1: 1.85))));
    }
  }

  void _wheel(Body on, double x, double y, double r, {bool drive = true}) {
    final w = world.add(Body(x, y, [Shape.circle(0, 0, r)], density: .55, mu: 1.45, group: 1, look: Look('wheel', size: r)));
    wheels.add(w);
    axles.add(world.add(Axle(on, w, hertz: car.spring)));
    if (!drive) axles.last.torque = 0;
  }

  double get speed => body.vx * cos(body.a) + body.vy * sin(body.a);
  int get carried => cargo.where((c) => (c.x - body.x).abs() < 2.4 && c.y < body.y + .9).length;

  /// Advances one small step of [dt] seconds, 1/120 at most.
  void step(double dt) {
    time += dt;
    for (final (b, path) in movers) {
      final (x, y, a) = path(time + dt);
      b.vx = (x - b.x) / dt;
      b.vy = (y - b.y) / dt;
      b.w = (a - b.a) / dt;
    }
    for (var i = _later.length - 1; i >= 0; i--) {
      final (b, at, x) = _later[i];
      if (body.x < at) continue;
      b
        ..x = x
        ..y = -99
        ..pull = 1
        ..im = 1 / b.mass;
      // Put it just above the road.
      var top = 1e9;
      for (final g in grounds) {
        for (var k = 0; k + 1 < g.length; k++) {
          if (g[k].$1 <= x && g[k + 1].$1 >= x) top = min(top, g[k].$2);
        }
      }
      b.y = top - 2.2;
      b.vx = 2;
      b.refresh();
      _later.removeAt(i);
    }
    if (state != RideState.crashed) _drive(dt);
    bump = 0;
    world.step(dt);
    grip = 0;
    var hurt = false;
    final down = <Body>{};
    for (final c in world.contacts) {
      final mine = c.a.group == 1 || c.b.group == 1;
      if (!mine) continue;
      if (c.a.look is Look && (c.a.look as Look).kind == 'wheel') down.add(c.a);
      if (c.b.look is Look && (c.b.look as Look).kind == 'wheel') down.add(c.b);
      bump = max(bump, c.force);
      final roof = (c.a == body && c.sa.fragile) || (c.b == body && c.sb.fragile);
      final other = c.a == body ? c.b : c.a;
      // Light things may fall on the roof; the road or a wall may not hit it.
      final shove = other.look is Look && const {'mill', 'hammer'}.contains((other.look as Look).kind);
      if (roof && !shove && (other.im == 0 || other.mass > 1.2) && c.force > .01) hurt = true;
      if (_loose.isNotEmpty) {
        final o = c.a.group == 1 ? c.b : c.a;
        if (o.im == 0) _touchedAt.putIfAbsent(o, () => time);
      }
    }
    grip = down.length;
    air = grip == 0 ? air + dt : 0;
    for (var i = _loose.length - 1; i >= 0; i--) {
      final (b, wait, im, ii) = _loose[i];
      final at = _touchedAt[b];
      if (at == null || time - at < wait) continue;
      b
        ..im = im
        ..ii = ii;
      _loose.removeAt(i);
    }
    world.bodies.where((b) => b.im > 0 && b.y > low + 12 && b.group != 1).toList().forEach(world.drop);
    if (state != RideState.going) return;
    _hurt = hurt ? _hurt + dt : max(0, _hurt - dt * 2);
    final over = cos(body.a) < -.1 && grip == 0 && air > .2 && body.vx.abs() + body.vy.abs() < 1.5;
    _flip = over ? _flip + dt : 0;
    if (_hurt > .05) return _crash('Your roof hit the ground');
    if (_flip > 1.2) return _crash('You got stuck');
    if (body.y > low + 5) return _crash('You fell off the track');
    if (body.x < -6.5) return _crash('That was the wrong way');
    if (body.x > finish + .6) {
      if (car.cargo > 0 && carried == 0) return _crash('All the melons are gone');
      _home += dt;
      if (_home > .25) state = RideState.won;
    }
  }

  void _crash(String s) {
    state = RideState.crashed;
    why = s;
  }

  void _drive(double dt) {
    final top = car.speed;
    for (var i = 0; i < axles.length; i++) {
      final a = axles[i], r = wheels[i].shapes.first.r, own = a.a == trailer;
      a.speed = own ? 0 : gas * (gas > 0 ? top : top * .6) / r;
      a.torque = own ? 0 : (gas == 0 ? .8 : car.power * (r / .4) * (gas * a.b.w < 0 ? 1.5 : 1) * .55);
      if (own) continue;
    }
    // In the air the gas lifts the nose and the brake pushes it down.
    if (grip == 0 && air > .05) {
      body.w -= gas * 5.2 * dt;
      body.w *= 1 - .6 * dt;
    }
  }

  /// Breaks the vehicle into its blocks. Called once, by the drawing side.
  List<Body> burst(Random r) {
    final out = <Body>[], c = cos(body.a), s = sin(body.a);
    final look = body.look as Look;
    for (final k in look.blocks) {
      if (k.flat) continue;
      final cx = k.pts.fold(0.0, (v, p) => v + p.$1) / k.pts.length, cy = k.pts.fold(0.0, (v, p) => v + p.$2) / k.pts.length;
      final pts = [for (final (x, y) in k.pts) (x - cx, y - cy)];
      final b = Body(body.x + cx * c - cy * s, body.y + cx * s + cy * c, [Shape.poly(pts)], density: .5, a: body.a, mu: .5, bounce: .2, group: 7, look: Look('bit', blocks: [Block(pts, k.z0, k.z1, k.color)]));
      b
        ..vx = body.vx * .6 + cx * 2 + (r.nextDouble() - .5) * 5
        ..vy = body.vy * .4 - 3 - r.nextDouble() * 4
        ..w = (r.nextDouble() - .5) * 14;
      out.add(world.add(b));
    }
    world.joints.removeWhere((j) => j is Axle || (j is Hinge && (j.a == body || j.b == body)));
    for (final w in wheels) {
      w
        ..vx += (r.nextDouble() - .5) * 5
        ..vy -= 2 + r.nextDouble() * 3;
    }
    final (hx, hy) = body.at(car.head.$1 - shiftX, car.head.$2 - shiftY);
    final h = Body(hx, hy, [Shape.circle(0, 0, .3)], density: .4, mu: .6, bounce: .5, group: 7, look: Look('head', size: .3, z0: 1.2, z1: 1.9));
    h
      ..vx = body.vx * .5
      ..vy = -6
      ..w = 5;
    out.add(world.add(h));
    world.drop(body);
    return out;
  }
}

/// Which of the possible tracks each level uses, found by tool/check_wheels.dart:
/// a robot has driven all of them to the end.
const salts = [
  '000000011000000000000000000000011001100000000013002000000000',
  '001000000000004000000010000004100010001121113001002000002000',
  '300000000101115011101081001001000012000011100000030100000000',
  '000001010010010210101011001000000012110000320200001070101001',
];

int wheelSeed(int level, int mode, int salt) => level * 7919 + mode * 104729 + salt * 1299709;
