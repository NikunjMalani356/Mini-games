import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import 'sky_planes.dart';

const skyDef = GameDef(
  id: 'sky',
  title: 'Sky Dodge',
  color: Color(0xFF2FB8A6),
  card: Color(0xFF93E3DA),
  ink: Color(0xFF5A2D1C),
  goal: 'Outfly the missiles and make them hit each other',
  howTo: [
    'Drag anywhere to steer. The plane never stops.',
    'Missiles are faster than you, but they turn slowly. Fly sharp curves and let them crash into each other.',
    'A red mark on the edge shows where a missile comes from. Yellow marks lead to stars.',
    'Pick up bubbles for a shield, a boost, slow motion, a star magnet or a blast.',
    'Good scores unlock new planes. Choose one before you take off.',
  ],
  create: SkyGame.new,
  thumb: _thumb,
  wide: true,
  tall: true,
  endless: true,
  pointsPerCoin: 8,
);

// ---- Planes ----

/// A plane looks up (to -y) and is about 2 units wide.
class _Plane {
  const _Plane(this.name, this.tell, this.need, this.speed, this.turn, this.color, this.trail);
  final String name, tell;

  /// The best score that unlocks it.
  final int need;
  final double speed, turn;
  final Color color;

  /// Where the two stripes in the air begin.
  final double trail;
}

const _planes = [
  _Plane('Raven', 'Light and easy', 0, 1, 1, Color(0xFF54463F), .98),
  _Plane('Swift', 'Turns sharply', 60, .98, 1.14, Color(0xFFE8413C), 1.0),
  _Plane('Falcon', 'Faster', 150, 1.1, 1.04, Color(0xFF2E63D8), .95),
  _Plane('Manta', 'Sharp and fast', 300, 1.08, 1.16, Color(0xFF7D4BE0), 1.1),
  _Plane('Comet', 'Very fast', 500, 1.2, 1.1, Color(0xFFFFA51F), .6),
  _Plane('Saucer', 'Turns on the spot', 800, 1.08, 1.4, Color(0xFF2FB85A), .9),
];

/// The right half of each outline, nose first. A hit counts only on this shape.
const _shapes = <List<(double, double)>>[
  [(0, -.64), (1, .2), (.87, .37), (.5, .1), (.3, .34), (0, .26)],
  [(0, -1.02), (.17, -.95), (.18, -.39), (1.1, -.29), (1.2, -.1), (1.1, .07), (.19, .16), (.07, .64), (.44, .69), (.5, .8), (.44, .9), (0, .96)],
  [(0, -1.2), (.12, -.65), (.24, -.42), (.24, -.15), (1.02, .25), (1.02, .7), (.24, .45), (.46, .84), (.46, .96), (.12, .86), (0, .86)],
  [(0, -.8), (1.25, .5), (1.1, .62), (.72, .36), (.5, .66), (.25, .46), (0, .66)],
  [(0, -1.25), (.125, -.95), (.25, -.3), (.27, .1), (.3, .28), (.66, .72), (.66, .96), (.17, .86), (0, .86)],
  [(0, -1), (.5, -.87), (.87, -.5), (1, 0), (.87, .5), (.5, .87), (0, 1)],
];

double _toSegment(Offset p, Offset a, Offset b) {
  final d = b - a, l = d.distanceSquared;
  final k = l == 0 ? 0.0 : (((p - a).dx * d.dx + (p - a).dy * d.dy) / l).clamp(0.0, 1.0);
  return (p - a - d * k).distance;
}

/// How far two short lines are apart, 0 when they cross.
double _between(Offset a, Offset b, Offset c, Offset d) {
  double side(Offset o, Offset p, Offset q) => (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);
  if (side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0) return 0;
  return [_toSegment(a, c, d), _toSegment(b, c, d), _toSegment(c, a, b), _toSegment(d, a, b)].reduce(min);
}

/// Draws plane [n] at the origin, looking up. [bank] from -1 to 1 tilts it.
void _drawPlane(Canvas c, int n, double r, {double bank = 0, double time = 0, bool boost = false}) {
  final col = _planes[n].color, lit = shade(col, .2 - bank * .12), dim = shade(col, -.14 + bank * .12);
  c.save();
  c.scale(r * (1 - .32 * bank.abs()), r);
  Path poly(List<(double, double)> p) => polygon([for (final (x, y) in p) Offset(x, y)]);
  void half(List<(double, double)> p, [Color? a, Color? b]) {
    c.drawPath(poly(p), fill(a ?? lit));
    c.drawPath(poly([for (final (x, y) in p) (-x, y)]), fill(b ?? dim));
  }

  if (n != 0 && n != 5) {
    // Engine fire.
    final l = (boost ? 1.1 : .5) + sin(time * 40) * .1;
    for (final x in n == 1 ? const <double>[] : (n == 4 ? const [0.0] : const [-.17, .17])) {
      c.drawPath(poly([(x - .1, .62), (x + .1, .62), (x, .62 + l)]), fill(const Color(0xFFFF8A1F)));
      c.drawPath(poly([(x - .05, .62), (x + .05, .62), (x, .62 + l * .55)]), fill(const Color(0xFFFFE27A)));
    }
  }
  switch (n) {
    case 0:
      // A dark flying wing with two slim engine fires.
      for (final (x, l) in [(-.2, .44 + sin(time * 41) * .07), (.2, .44 + cos(time * 37) * .07)]) {
        final k = boost ? 1.9 : 1.0;
        c.drawPath(poly([(x - .045, .3), (x + .045, .3), (x + .012, .3 + l * k), (x - .012, .3 + l * k)]), fill(const Color(0xFFF26A1B)));
        c.drawPath(poly([(x - .03, .3), (x + .03, .3), (x, .3 + l * k * .6)]), fill(const Color(0xFFFFC02E)));
      }
      half(const [(0, -.64), (-1.0, .2), (-.87, .37), (-.5, .1), (-.3, .34), (0, .26)], shade(col, .03 - bank * .1), shade(col, -.03 + bank * .1));
      for (final x in const [-.2, .2]) {
        rr(c, Rect.fromLTRB(x - .075, -.14, x + .075, .25), .07, const Color(0xFF7A695D));
        c.drawRect(Rect.fromLTRB(x - .075, .17, x + .075, .25), fill(const Color(0xFF362B28)));
      }
      c.drawPath(poly(const [(0, -.42), (-.1, -.2), (-.07, .2), (.07, .2), (.1, -.2)]), fill(const Color(0xFF3A2E2A)));
      c.drawPath(poly(const [(0, -.37), (-.07, -.2), (0, -.13), (.07, -.2)]), fill(const Color(0xFF86CBE6)));
    case 1:
      half(const [(0, -.42), (-1.15, -.3), (-1.2, .06), (0, .16)]);
      half(const [(0, .6), (-.48, .68), (-.5, .9), (0, .92)]);
      half(const [(0, -.85), (-.17, -.7), (-.2, .1), (-.1, .9), (0, .95)], shade(col, .34), shade(col, .08));
      for (final x in const [-.8, .8]) c.drawCircle(Offset(x, -.12), .13, fill(Colors.white));
      c.drawOval(Rect.fromCenter(center: const Offset(0, -.2), width: .22, height: .4), fill(const Color(0xFF8FE3FF)));
      c.drawLine(Offset(cos(time * 45) * .5, -.9), Offset(-cos(time * 45) * .5, -.9), stroke(const Color(0xFF5A4636), .09));
      c.drawCircle(const Offset(0, -.9), .09, fill(Pal.sun));
    case 2:
      half(const [(0, -.3), (-1.0, .42), (-1.0, .62), (0, .4)]);
      half(const [(0, .5), (-.46, .82), (-.46, .96), (0, .8)]);
      half(const [(0, -1.2), (-.16, -.7), (-.22, .3), (-.24, .72), (0, .72)], const Color(0xFFF2F6FF), const Color(0xFFCBD6EE));
      c.drawPath(poly(const [(0, -1.2), (-.1, -.9), (.1, -.9)]), fill(col));
      c.drawOval(Rect.fromCenter(center: const Offset(0, -.5), width: .17, height: .42), fill(const Color(0xFF253A6B)));
    case 3:
      half(const [(0, -.8), (-1.25, .5), (-1.1, .62), (-.72, .36), (-.5, .66), (-.25, .46), (0, .66)]);
      half(const [(0, -.8), (-.24, -.1), (-.18, .5), (0, .55)], shade(col, .36), shade(col, .1));
      c.drawOval(Rect.fromCenter(center: const Offset(0, -.28), width: .2, height: .36), fill(const Color(0xFFFFE27A)));
      for (final x in const [-.66, .66]) c.drawCircle(Offset(x, .2), .08, fill(const Color(0xFFFFE27A)));
    case 4:
      half(const [(0, .05), (-.66, .72), (-.6, .92), (0, .66)], const Color(0xFF454B66), const Color(0xFF32374F));
      half(const [(0, -1.25), (-.2, -.82), (-.27, -.1), (-.22, .7), (0, .7)]);
      c.drawPath(poly(const [(0, -1.25), (-.16, -.9), (.16, -.9)]), fill(const Color(0xFFE8413C)));
      c.drawCircle(const Offset(0, -.42), .14, fill(Colors.white));
      c.drawCircle(const Offset(0, -.42), .095, fill(const Color(0xFF35B8E8)));
    default:
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 2.0, height: 1.75), fill(dim));
      c.drawOval(Rect.fromCenter(center: const Offset(0, -.06), width: 1.9, height: 1.6), fill(lit));
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4 + time * 2;
        c.drawCircle(Offset(cos(a) * .74, sin(a) * .62 - .04), .085, fill(i.isEven ? const Color(0xFFFFE27A) : Colors.white));
      }
      c.drawCircle(const Offset(0, -.08), .45, fill(const Color(0xFFC9F6FF)));
      c.drawCircle(const Offset(0, -.02), .27, fill(const Color(0xFF8BE36B)));
      for (final x in const [-.1, .1]) c.drawCircle(Offset(x, -.06), .065, fill(Pal.ink));
      c.drawCircle(const Offset(-.16, -.28), .09, fill(alpha(Colors.white, .8)));
  }
  c.restore();
}

// ---- Missiles ----

/// How one sort of missile flies. It pushes forward where it looks; its way
/// follows with some delay, so in a tight curve it slides outwards.
class _Sort {
  const _Sort(this.speed, this.turn, this.grip, this.fuel, this.size, this.color, this.fins, this.lead, {this.slim = false});
  final double speed, turn, grip, fuel, size;
  final Color color, fins;

  /// How far it aims ahead of the plane, from 0 to 1.
  final double lead;

  /// A slim body with a sharp nose.
  final bool slim;
}

const _sorts = [
  _Sort(1.3, 1.75, 3.6, 15, 1, Color(0xFF75655A), Color(0xFF54463F), 0), // The common one.
  _Sort(1.18, 2.35, 4.6, 16, 1, Color(0xFF006D69), Color(0xFF005550), .1), // Turns well.
  _Sort(1.8, 1.1, 2.9, 12.5, 1, Color(0xFF4A2418), Color(0xFF250A06), .35, slim: true), // A fast dart.
  _Sort(1.08, 1.5, 3.0, 11, 1.45, Color(0xFF7A5AB0), Color(0xFF553A86), 0), // Opens into three.
  _Sort(1.45, 1.6, 4.0, 7, .78, Color(0xFF7A5AB0), Color(0xFF553A86), 0, slim: true), // One of the three.
];

/// Draws a missile at the origin that looks to the right, about 10 [u] long.
void _drawMissile(Canvas c, _Sort s, double u, {double show = 1, double light = 0}) {
  Color tone(Color a) => alpha(Color.lerp(a, Colors.white, light)!, show);
  final body = fill(tone(s.color));
  if (s.slim) {
    c.drawPath(
      Path()
        ..moveTo(-2.2 * u, -1.3 * u)
        ..lineTo(1.6 * u, -1.35 * u)
        ..quadraticBezierTo(4.6 * u, -1.1 * u, 6.2 * u, 0)
        ..quadraticBezierTo(4.6 * u, 1.1 * u, 1.6 * u, 1.35 * u)
        ..lineTo(-2.2 * u, 1.3 * u)
        ..close(),
      body,
    );
  } else {
    c.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(-2.2 * u, -1.45 * u, 4.9 * u, 1.45 * u), topRight: Radius.circular(1.45 * u), bottomRight: Radius.circular(1.45 * u)), body);
  }
  c.drawPath(
    polygon([for (final (x, y) in const [(-5.1, -.5), (-4.6, -.5), (-4.6, -2.8), (-3.6, -2.8), (-2.1, -1.4), (-2.1, 1.4), (-3.6, 2.8), (-4.6, 2.8), (-4.6, .5), (-5.1, .5)]) Offset(x * u, y * u)]),
    fill(tone(s.fins)),
  );
}

class _Missile {
  _Missile(this.sort, this.p, this.a, this.v, this.fuel);
  final int sort;
  Offset p, v;

  /// Where it was one moment ago.
  late Offset was = p;
  double a, fuel, age = 0, sinceMark = 0, near = 999, calm = 0;
  bool gone = false;
  _Sort get s => _sorts[sort];
  double get show => min(1, clamp01((fuel + 1.2) / 1.2));
  bool get live => fuel > -.25;

  /// Nose and tail, [k] of the way from the last place to this one.
  (Offset, Offset) ends(double k) {
    final at = Offset.lerp(was, p, k)!, d = Offset.fromDirection(a, s.size);
    return (at + d * (s.slim ? 6.0 : 3.9), at - d * 4.2);
  }
}

/// A short dash of smoke that grows and fades.
class _Smoke {
  _Smoke(this.p, this.d, this.w);
  final Offset p, d;
  final double w;
  double age = 0;
}

class _Blast {
  _Blast(this.p, this.size, Random r)
      : puffs = [
          for (var i = 0; i < 15; i++) (Offset.fromDirection(i * 2 * pi / 15 + r.nextDouble() * .5, .55 + r.nextDouble() * .45), .32 + r.nextDouble() * .22),
        ],
        fire = [for (var i = 0; i < 6; i++) (Offset.fromDirection(r.nextDouble() * 2 * pi, r.nextDouble() * .42), .2 + r.nextDouble() * .17, i % 3)];
  final Offset p;
  final double size;
  final List<(Offset, double)> puffs;
  final List<(Offset, double, int)> fire;
  double age = 0;
}

/// Something to collect. Kind 0 is a star.
class _Item {
  _Item(this.kind, this.p);
  final int kind;
  Offset p;
  double age = 0;
}

const _kinds = [
  ('Star', Color(0xFFFFA51F), Icons.star_rounded),
  ('Shield', Color(0xFF2E8BFF), Icons.shield_rounded),
  ('Boost', Color(0xFFFF6A3D), Icons.bolt_rounded),
  ('Slow motion', Color(0xFF8B5CF6), Icons.hourglass_bottom_rounded),
  ('Magnet', Color(0xFFE8417E), Icons.attractions_rounded),
  ('Blast', Color(0xFF16A37B), Icons.flare_rounded),
];

class _Tag {
  _Tag(this.s, this.p, this.color, this.size);
  final String s;
  final Offset p;
  final Color color;
  final double size;
  double age = 0;
}

/// Colors of the day: sky and words.
const _skies = [
  (Color(0xFF93E3DA), Color(0xFF5A2D1C)),
  (Color(0xFF8CCBFF), Color(0xFF1E3A66)),
  (Color(0xFFFFC68A), Color(0xFF6E2C1B)),
  (Color(0xFFE58FB4), Color(0xFF571B45)),
  (Color(0xFF4B5AA8), Color(0xFFFFFFFF)),
  (Color(0xFF2A2F63), Color(0xFFFFFFFF)),
];

/// One flat cloud, about 3.3 [r] wide. [form] mirrors it.
void _cloud(Canvas c, Offset p, double r, int form, Paint paint) {
  final sx = form.isEven ? r : -r, sy = form < 2 ? r : -r;
  for (final (x, y, k) in const [(0.0, 0.0, 1.0), (.72, -.42, .82), (-.82, .22, .7), (.1, .55, .66), (1.25, -.12, .46), (-.3, -.5, .55), (-.28, .95, .42), (.72, .38, .5)]) {
    c.drawCircle(p + Offset(x * sx, y * sy), k * r, paint);
  }
}

class SkyGame extends MiniGame {
  static const _pace = 158.0, _spin = 3.1, _smokeLife = 6.5;

  Offset _p = Offset.zero, _was = Offset.zero, _cam = Offset.zero;
  double _a = -pi / 2, _want = -pi / 2, _bank = 0;
  int _plane = 0;
  double _grow = 2.9;
  bool _fly = false, _dead = false;
  double _air = 0, _clock = 0, _slide = 0, _deny = 0, _deadAt = 0;
  int _stars = 0, _wrecks = 0, _score = 0, _chain = 0;
  double _bonus = 0, _lastWreck = -9, _safe = 0;
  late int _lives, _maxL;

  final _missiles = <_Missile>[];
  final _smoke = <_Smoke>[];
  final _blasts = <_Blast>[];
  final _items = <_Item>[];
  final _tags = <_Tag>[];
  final _tips = <(Offset, Offset)>[]; // The stripes behind the wings.
  double _tipIn = 0, _nextMissile = 1.2, _nextStar = 0, _nextGift = 9, _sent = 0;

  /// Seconds left of each gift.
  final _left = Float64List(6);
  double _pulse = -1;

  // The joystick.
  Offset? _base, _thumbAt;
  int? _finger;
  double _auto = 0;

  double get _heat => min(1.25, spec.t * .6 + _air / 150);
  double get _slow => _left[3] > 0 ? .5 : 1;

  @override
  Color get bg => _sky.$1;
  @override
  bool get darkBg => false;
  @override
  bool get realtime => true;
  @override
  bool get fullScreen => true;
  @override
  bool get multiTouch => true;
  @override
  int get softScore => _score;

  (Color, Color) get _sky {
    final t = _air / 32, i = t.floor(), k = easeInOut((t - i - .7) / .3);
    final a = _skies[i % _skies.length], b = _skies[(i + 1) % _skies.length];
    return (Color.lerp(a.$1, b.$1, k)!, Color.lerp(a.$2, b.$2, k)!);
  }

  static int get _bestEver => Difficulty.values.map((d) => Store.best('sky', d)).reduce(max);

  @override
  void start() {
    _lives = _maxL = const [3, 2, 2, 1][spec.diff.index];
    _plane = Store.pick('plane').clamp(0, _planes.length - 1);
    if (_planes[_plane].need > _bestEver) _plane = 0;
    SkyArt.init();
    SkyArt.fly(_plane, this);
    for (var i = 0; i < 3; i++) _items.add(_Item(0, Offset.fromDirection(rng.nextDouble() * 2 * pi, 230 + rng.nextDouble() * 200)));
  }

  @override
  void close() => SkyArt.rest(this);

  // ---- Before the start: pick a plane ----

  void _choose(int d) {
    _plane = (_plane + d) % _planes.length;
    _slide = d.toDouble();
    sfx(Sfx.select);
    buzz(0);
    if (_planes[_plane].need <= _bestEver) {
      Store.setPick('plane', _plane);
      SkyArt.fly(_plane, this);
    }
  }

  void _takeOff() {
    _fly = true;
    sfx(Sfx.whoosh);
    refresh();
  }

  // ---- Fingers ----

  @override
  void onFinger(int id, Offset? p) {
    if (p == null) {
      if (id == _finger) {
        _finger = null;
        _base = _thumbAt = null;
      }
      return;
    }
    if (_dead) return;
    if (!_fly && _finger == null) {
      for (final d in const [-1, 1]) {
        if ((p - _view(_p) - Offset(d * 122.0, 0)).distance < 46) return _choose(d);
      }
      if (_planes[_plane].need > _bestEver) {
        _deny = .4;
        return sfx(Sfx.wrong);
      }
    }
    if (_finger == null) {
      _finger = id;
      _base = p;
    }
    if (id != _finger) return;
    _thumbAt = p;
    final d = p - _base!;
    if (d.distance < 9) return;
    _want = d.direction;
    _auto = 0;
    if (!_fly) _takeOff();
    // The ring comes along when the finger goes too far.
    if (d.distance > 72) _base = p - d / d.distance * 72;
  }

  /// The plane flies by itself for some seconds.
  @override
  bool hint() {
    if (over || _dead) return false;
    if (!_fly) _takeOff();
    _auto = 3;
    return true;
  }

  // ---- Flying ----

  static double _toward(double a, double b, double m) {
    var d = (b - a) % (2 * pi);
    if (d > pi) d -= 2 * pi;
    return a + d.clamp(-m, m);
  }

  double get _speed => _pace * _planes[_plane].speed * (_left[2] > 0 ? 1.75 : 1);

  /// Moves a missile for [dt] towards [goal], which flies with [gv].
  static (Offset, double, Offset) _steer(_Sort s, Offset p, double a, Offset v, Offset goal, Offset gv, double dt, double fast, bool burns) {
    if (burns) {
      final far = (goal - p).distance, aim = goal + gv * (s.lead * far / (_pace * s.speed));
      a = _toward(a, (aim - p).direction, s.turn * dt * fast);
    }
    final k = 1 - exp(-s.grip * dt);
    v += (Offset.fromDirection(a, _pace * s.speed * fast * (burns ? 1 : .55)) - v) * k;
    return (p + v * dt, a, v);
  }

  double get _fast => .9 + min(1, _heat) * .24;

  @override
  void update(double dt) {
    _clock += dt;
    _slide = approach(_slide, 0, dt, 9);
    _grow = approach(_grow, _fly ? 1 : 2.9, dt, 5);
    _deny = max(0, _deny - dt);
    if (_dead) dt *= _clock - _deadAt < .55 ? .22 : 1;
    final w = dt * _slow; // Missiles and smoke feel slow motion, the plane does not.
    for (final s in _smoke) s.age += w;
    _smoke.removeWhere((s) => s.age > _smokeLife);
    for (final b in _blasts) b.age += dt;
    _blasts.removeWhere((b) => b.age > 1.3);
    for (final t in _tags) t.age += dt;
    _tags.removeWhere((t) => t.age > 1.2);
    for (final i in _items) i.age += dt;
    if (_pulse >= 0) _pulse = _pulse > 1 ? -1 : _pulse + dt * 1.6;

    _was = _p;
    if (_fly && !_dead && !over) {
      _air += dt;
      _safe = max(0, _safe - dt);
      for (var i = 1; i < 6; i++) _left[i] = max(0, _left[i] - dt);
      _auto = max(0, _auto - dt);
      if (_auto > 0) _pilot();
      final was = _a;
      _a = _toward(_a, _want, _spin * _planes[_plane].turn * (_left[2] > 0 ? 1.12 : 1) * dt);
      var d = (_a - was) / max(dt, 1e-4) / _spin;
      _bank = approach(_bank, d.clamp(-1.0, 1.0), dt, 9);
      _p += Offset.fromDirection(_a, _speed * dt);
      _tipIn -= dt;
      if (_tipIn <= 0) {
        _tipIn = .03;
        final side = Offset.fromDirection(_a + pi / 2, _half * _planes[_plane].trail * cos(_bank * SkyArt.lean));
        // The stripes begin behind the wing tips.
        final back = _p - Offset.fromDirection(_a, _half * const [.3, .05, .6, .55, .85, .15][_plane]);
        _tips.add((back - side, back + side));
        if (_tips.length > 6) _tips.removeAt(0);
      }
      _send(dt);
      _bonusScore();
    } else if (!_fly) {
      // Gliding along until the player is ready.
      _p += Offset.fromDirection(_a, _pace * .45 * dt);
      _bank = sin(_clock * 1.6) * .12;
    }
    _cam = _dead ? _cam : approachO(_cam, _p + Offset.fromDirection(_a, 26), dt, 10);
    _moveMissiles(w);
    _collect(dt);
  }

  void _bonusScore() {
    final s = _air.floor() + _bonus.round();
    if (s == _score) return;
    _score = s;
    host.submitBest(s);
    refresh();
  }

  /// How far the edge of the screen is from the plane.
  double get _reach => Offset(size.width, size.height).distance / 2 / _zoom;

  void _send(double dt) {
    final h = _heat;
    _nextMissile -= dt * _slow;
    final most = (2 + h * 5.5).floor(), flying = _missiles.where((m) => m.live).length;
    if (_nextMissile <= 0 && flying < most) {
      // Now and then two come from both sides: a good chance for a crash.
      final pair = _sent > 2 && rng.nextDouble() < .38 + h * .15, a = rng.nextDouble() * 2 * pi;
      _launch(a);
      if (pair && flying + 1 < most + 1) _launch(a + pi + (rng.nextDouble() - .5) * .8);
      _nextMissile = 3.9 - 2.5 * min(1, h) + rng.nextDouble() * .8;
    }
    _nextStar -= dt;
    if (_nextStar <= 0 && _items.where((i) => i.kind == 0).length < 4) {
      _nextStar = 2.2;
      final a = _a + (rng.nextDouble() - .5) * 4.4, at = _p + Offset.fromDirection(a, 300 + rng.nextDouble() * 260);
      if (rng.nextInt(5) == 0) {
        // A curve of stars.
        final b = rng.nextDouble() * 2 * pi;
        for (var i = 0; i < 5; i++) _items.add(_Item(0, at + Offset.fromDirection(b + i * .42, 90)));
      } else {
        _items.add(_Item(0, at));
      }
    }
    _nextGift -= dt;
    if (_nextGift <= 0) {
      _nextGift = 12 + rng.nextDouble() * 6;
      final pool = [1, 1, 2, 3, 4, if (_air > 25) 5];
      _items.add(_Item(pool[rng.nextInt(pool.length)], _p + Offset.fromDirection(_a + (rng.nextDouble() - .5) * 3, 340 + rng.nextDouble() * 160)));
    }
    _items.removeWhere((i) => (i.p - _p).distance > 1100);
  }

  void _launch(double a) {
    _sent++;
    final bag = [0, 0, 0, if (_air > 14) ...[1, 1], if (_air > 30) ...[2, 2], if (_air > 48) 3];
    final k = bag[rng.nextInt(bag.length)], at = _p + Offset.fromDirection(a, _reach + 210), look = (_p - at).direction;
    _missiles.add(_Missile(k, at, look, Offset.fromDirection(look, _pace * _sorts[k].speed), _sorts[k].fuel + rng.nextDouble() * 2));
    sfx(Sfx.tick, volume: .5);
  }

  void _moveMissiles(double dt) {
    final gv = _dead ? Offset.zero : Offset.fromDirection(_a, _speed);
    final split = <_Missile>[];
    for (final m in _missiles) {
      m.age += dt;
      m.fuel -= dt;
      final burns = m.fuel > 0 && !_dead;
      m.was = m.p;
      final (np, na, nv) = _steer(m.s, m.p, m.a, m.v, _p, gv, dt, _fast, burns);
      m
        ..p = np
        ..a = na
        ..v = nv;
      m.sinceMark += (m.p - m.was).distance;
      if (m.fuel > 0 && m.sinceMark > 8.6) {
        m.sinceMark = 0;
        _smoke.add(_Smoke(m.p - Offset.fromDirection(m.a, 9 * m.s.size), Offset.fromDirection(m.v.direction, 1.5), m.s.size));
      }
      if (m.sort == 3 && m.fuel < m.s.fuel - 2.6 && (m.p - _p).distance < 290 && !_dead) {
        m.gone = true;
        _blasts.add(_Blast(m.p, 22, rng));
        for (final d in const [-.55, 0.0, .55]) split.add(_Missile(4, m.p + Offset.fromDirection(m.a + d * 2, 16), m.a + d, m.v + Offset.fromDirection(m.a + d, 90), _sorts[4].fuel)..age = -.35);
        if (_seen(m.p)) sfx(Sfx.pop);
      }
    }
    _missiles.addAll(split);
    // Two missiles meet.
    for (var i = 0; i < _missiles.length; i++) {
      final a = _missiles[i];
      if (a.gone || !a.live) continue;
      for (var j = i + 1; j < _missiles.length; j++) {
        final b = _missiles[j];
        if (b.gone || !b.live || (a.age < 0 && b.age < 0)) continue;
        if (!_touch(a, b)) continue;
        a.gone = b.gone = true;
        _wreck((a.p + b.p) / 2, 2);
        break;
      }
    }
    if (!_dead && _fly) {
      for (final m in _missiles) {
        if (m.gone || !m.live) continue;
        final d = (m.p - _p).distance;
        m.calm = max(0, m.calm - dt);
        if (_pulse >= 0 && d < _pulse * 420) {
          m.gone = true;
          _wreck(m.p, 1);
          continue;
        }
        if (d < 60 && _struck(m)) {
          if (_safe > 0) continue;
          m.gone = true;
          _hit(m);
          if (_dead) break;
          continue;
        }
        // Just missed: counts when it moves away again.
        if (d < m.near) {
          m.near = d;
        } else if (m.near < 30 && d > m.near + 14) {
          if (m.calm <= 0 && _safe <= 0) {
            _bonus += 2;
            _tags.add(_Tag('Close! +2', _p - const Offset(0, 34), const Color(0xFF2E8BFF), 14));
            sfx(Sfx.whoosh, volume: .5);
            buzz(0);
            m.calm = 2;
          }
          m.near = 999;
        } else if (d > 90) {
          m.near = 999;
        }
      }
    }
    _missiles.removeWhere((m) => m.gone || m.fuel < -1.2);
  }

  /// Two missiles really touch. The way since the last picture is checked too,
  /// so that fast ones cannot pass through each other.
  static bool _touch(_Missile a, _Missile b) {
    if ((a.p - b.p).distance > 40) return false;
    for (final k in const [.25, .5, .75, 1.0]) {
      final (an, at) = a.ends(k);
      final (bn, bt) = b.ends(k);
      if (_between(an, at, bn, bt) < 1.5 * (a.s.size + b.s.size)) return true;
    }
    return false;
  }

  /// Half the width of the plane.
  double get _half => _plane == 0 ? 18.6 : 16.5;

  /// The missile touches the outline of the plane, or its bubble.
  bool _struck(_Missile m) {
    for (final k in const [.25, .5, .75, 1.0]) {
      final at = Offset.lerp(_was, _p, k)!;
      final (nose, tail) = m.ends(k);
      if (_left[1] > 0) {
        if (_toSegment(at, nose, tail) < 27 + m.s.size) return true;
        continue;
      }
      // Into the plane's own view: nose up, half the width is 1.
      final ca = cos(-_a - pi / 2), sa = sin(-_a - pi / 2), wide = _half * cos(_bank * SkyArt.lean);
      Offset own(Offset q) {
        final d = q - at;
        return Offset((d.dx * ca - d.dy * sa) / wide, (d.dx * sa + d.dy * ca) / _half);
      }

      final n = own(nose), t = own(tail), line = _shapes[_plane];
      final all = [for (final (x, y) in line) Offset(x, y), for (final (x, y) in line.reversed) Offset(-x, y)];
      if (polygon(all).contains(n) || polygon(all).contains(t)) return true;
      for (var i = 0; i < all.length; i++) {
        if (_between(n, t, all[i], all[(i + 1) % all.length]) * _half < 1.2 * m.s.size) return true;
      }
    }
    return false;
  }

  bool _seen(Offset p) => (Offset.zero & size).inflate(60).contains(_view(p));

  void _wreck(Offset p, int n) {
    _blasts.add(_Blast(p, 30, rng));
    if (_dead) return;
    _chain = _clock - _lastWreck < 2.2 ? _chain + 1 : 1;
    _lastWreck = _clock;
    _wrecks += n;
    final pts = (n == 2 ? 10 : 5) * min(_chain, 5);
    _bonus += pts;
    final near = _seen(p);
    _tags.add(_Tag(_chain > 1 ? 'x$_chain  +$pts' : '+$pts', near ? p : _p - const Offset(0, 54), const Color(0xFFE8632C), 16 + min(8, _chain * 2)));
    if (near) {
      fx.shake(5);
      sfx(Sfx.boom, volume: .7);
      buzz(1);
    }
    if (_chain > 1) sfx(Sfx.merge(_chain + 2));
  }

  void _hit(_Missile m) {
    if (_left[1] > 0) {
      _left[1] = 0;
      _safe = 1.2;
      _wreck(m.p, 1);
      fx.ring(_view(_p), _kinds[1].$2, size: 70);
      sfx(Sfx.shatter);
      return;
    }
    _blasts.add(_Blast((m.p + _p) / 2, _lives > 1 ? 34 : 46, rng));
    fx.shake(18);
    sfx(Sfx.boom);
    buzz(2);
    _lives--;
    refresh();
    if (_lives > 0) {
      _safe = 2.4;
      _tags.add(_Tag(_lives == 1 ? 'Last life!' : '$_lives lives left', _p - const Offset(0, 46), const Color(0xFFD9363E), 18));
      // The others lose sight for a moment, so that no second hit follows at once.
      for (final o in _missiles) {
        if (o != m && (o.p - _p).distance < 170) o.fuel = min(o.fuel, .1);
      }
      return;
    }
    _dead = true;
    _deadAt = _clock;
    _finger = null;
    _base = _thumbAt = null;
    for (var i = 0; i < 3; i++) after(.25 + i * .2, () => _blasts.add(_Blast(_p + Offset(rng.nextDouble() - .5, rng.nextDouble() - .5) * 44, 26, rng)));
    final t = '${_air ~/ 60}:${(_air.floor() % 60).toString().padLeft(2, '0')}';
    final now = [for (final p in _planes) if (p.need > _bestAtStart && p.need <= _score) p.name];
    after(.9, () => lose(now.isNotEmpty ? 'New plane unlocked: ${now.last}!' : '$t in the air, $_stars ${_stars == 1 ? 'star' : 'stars'}${_wrecks > 0 ? ',\n$_wrecks missiles wrecked' : ''}'));
  }

  late final int _bestAtStart = _bestEver;

  void _collect(double dt) {
    if (_dead || !_fly) return;
    for (final i in _items) {
      final d = (_p - i.p).distance;
      if (i.kind == 0 && _left[4] > 0 && d < 300) i.p += (_p - i.p) / max(1.0, d) * min(d, 420 * dt);
      if (d > 27) continue;
      i.age = -1;
      final v = _view(i.p);
      if (i.kind == 0) {
        _stars++;
        _bonus += 5;
        fx.burst(v, _kinds[0].$2, n: 9, stars: true);
        sfx(Sfx.star);
        continue;
      }
      final (name, col, _) = _kinds[i.kind];
      _left[i.kind] = const <double>[0, 14, 4.5, 6, 11, .1][i.kind];
      if (i.kind == 5) {
        _pulse = 0;
        fx.shake(8);
      }
      _bonus += 3;
      _tags.add(_Tag('$name!', _p - const Offset(0, 46), col, 18));
      fx.ring(v, col, size: 54);
      sfx(Sfx.combo);
      buzz(1);
    }
    _items.removeWhere((i) => i.age < 0);
  }

  /// Tries a few curves in mind and takes the one that stays farthest from harm.
  void _pilot() {
    var best = -1e9, take = _a;
    for (final d in const [-2.6, -1.3, -.6, 0.0, .6, 1.3, 2.6]) {
      var p = _p, a = _a, low = 400.0;
      final ms = [for (final m in _missiles) if (m.live && (m.p - _p).distance < 420) (m.s, m.p, m.a, m.v)];
      for (var k = 0; k < 16; k++) {
        a = _toward(a, _a + d, _spin * _planes[_plane].turn * .08);
        final v = Offset.fromDirection(a, _speed);
        p += v * .08;
        for (var i = 0; i < ms.length; i++) {
          final (s, mp, ma, mv) = ms[i];
          final (np, na, nv) = _steer(s, mp, ma, mv, p, v, .08, _fast, true);
          ms[i] = (s, np, na, nv);
          low = min(low, (np - p).distance);
        }
      }
      for (final i in _items) low += max(0, 60 - (i.p - p).distance) * .5;
      low -= d.abs() * 2;
      if (low > best) {
        best = low;
        take = _a + d;
      }
    }
    _want = take;
  }

  // ---- Drawing ----

  double get _zoom => (size.shortestSide / 390).clamp(.9, 1.5);
  Offset get _mid => Offset(size.width / 2, size.height * .43);
  Offset _view(Offset p) => _mid + (p - _cam) * _zoom;

  static double _rnd(int a, int b) {
    final v = sin(a * 127.1 + b * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  void _clouds(Canvas c, Rect r, double gap, double big, Color col, int salt) {
    final at = _cam, z = _zoom;
    final x0 = ((r.left - _mid.dx) / z + at.dx) / gap, x1 = ((r.right - _mid.dx) / z + at.dx) / gap;
    final y0 = ((r.top - _mid.dy) / z + at.dy) / gap, y1 = ((r.bottom - _mid.dy) / z + at.dy) / gap;
    final paint = fill(col);
    for (var x = x0.floor() - 1; x <= x1.floor() + 1; x++) {
      for (var y = y0.floor() - 1; y <= y1.floor() + 1; y++) {
        double q(int i) => _rnd(x * 7 + i * 3 + salt, y * 5 + i * 11);
        if (q(0) < .25) continue;
        final m = _mid + (Offset((x + .15 + q(1) * .7) * gap, (y + .15 + q(2) * .7) * gap) - at) * z;
        _cloud(c, m, big * (.8 + q(3) * .3) * z, (x * 3 + y * 5) % 4, paint);
      }
    }
  }

  @override
  void paintWorld(Canvas c, Rect screen) {
    final sky = _sky.$1, z = _zoom;
    c.save();
    c.clipRect(screen);
    c.drawRect(screen, fill(sky));
    final night = clamp01((.5 - sky.computeLuminance()) * 3);
    if (night > 0) {
      for (var i = 0; i < 60; i++) {
        final x = (_rnd(i, 1) * screen.width * 1.3 - _cam.dx * _zoom) % screen.width, y = (_rnd(i, 2) * screen.height * 1.3 - _cam.dy * _zoom) % screen.height;
        c.drawCircle(screen.topLeft + Offset(x, y), 1 + _rnd(i, 3), fill(alpha(Colors.white, night * (.35 + .4 * _rnd(i, 4)))));
      }
    }
    _clouds(c, screen, 300, 27, Color.lerp(sky, Colors.white, .2 - night * .12)!, 3);
    _clouds(c, screen, 330, 35, Color.lerp(sky, Colors.white, .38 - night * .24)!, 40);
    if (_left[3] > 0) c.drawRect(screen, fill(alpha(_kinds[3].$2, .12 * min(1, _left[3]))));

    _paintSmoke(c, screen);
    if (_pulse >= 0) {
      final k = clamp01(_pulse);
      c.drawCircle(_view(_p), k * 420 * z, fill(alpha(Colors.white, .22 * (1 - k))));
      c.drawCircle(_view(_p), k * 420 * z, stroke(alpha(_kinds[5].$2, 1 - k), 7 * z));
    }
    for (final i in _items) _paintItem(c, i);
    for (final m in _missiles) _paintMissile(c, m);
    for (final b in _blasts) if (b.size < 45) _paintBlast(c, b);
    if (!_dead) _paintPlane(c);
    for (final b in _blasts) if (b.size >= 45) _paintBlast(c, b);
    for (final t in _tags) {
      final a = clamp01((1.2 - t.age) / .3), w = textWidth(t.s, t.size) + t.size * 1.2, h = t.size * 1.6;
      at(c, _view(t.p) - Offset(0, 20 * easeOut(t.age)), backOut(t.age / .2), () {
        rr(c, Rect.fromCenter(center: Offset.zero, width: w, height: h), h / 2, alpha(t.color, a));
        text(c, t.s, Offset.zero, t.size, alpha(Colors.white, a));
      });
    }
    c.restore();
  }

  /// All dashes of about the same age go out in one call.
  void _paintSmoke(Canvas c, Rect screen) {
    const steps = 10;
    final sets = List.generate(steps, (_) => <double>[]), box = screen.inflate(20);
    for (final s in _smoke) {
      final p = _view(s.p);
      if (!box.contains(p)) continue;
      final k = s.age / _smokeLife, d = s.d * _zoom * (1 + k * .5);
      sets[min(steps - 1, (k * steps).floor())].addAll([p.dx - d.dx, p.dy - d.dy, p.dx + d.dx, p.dy + d.dy]);
    }
    for (var i = 0; i < steps; i++) {
      if (sets[i].isEmpty) continue;
      final k = i / steps;
      c.drawRawPoints(PointMode.lines, Float32List.fromList(sets[i]), stroke(alpha(Colors.white, .95 * pow(1 - k, 1.5).toDouble()), (2.3 + k * 4.2) * _zoom));
    }
  }

  void _paintMissile(Canvas c, _Missile m) {
    final p = _view(m.p);
    if (!_seen(m.p)) return;
    c.save();
    c.translate(p.dx, p.dy);
    final u = m.s.size * _zoom, show = m.show * clamp01(m.age / .2 + (m.sort == 4 ? 1 : .2));
    // Brighter metal at night.
    final night = clamp01((.5 - _sky.$1.computeLuminance()) * 3);
    if (!SkyArt.missile(c, m.sort, u, m.a, show: show, light: night * .28)) {
      c.rotate(m.a);
      _drawMissile(c, m.s, u, show: show, light: night * .45);
    }
    c.restore();
  }

  void _paintBlast(Canvas c, _Blast b) {
    final p = _view(b.p), s = b.size * _zoom, k = b.age / 1.3, grow = easeOut(b.age / .35), out = 1 - easeInOut((k - .45) / .55);
    for (final (d, r) in b.puffs) c.drawCircle(p + d * s * grow * (1 + k * .35), s * r * (.5 + .5 * grow) * (.35 + .65 * out), fill(alpha(Colors.white, .96 * out)));
    final f = 1 - easeInOut((b.age - .25) / .55);
    if (f <= .01) return;
    c.drawCircle(p, s * .55 * grow * f, fill(const Color(0xFFF22B1D)));
    for (final (d, r, i) in b.fire) c.drawCircle(p + d * s * grow * 1.2, s * r * 1.5 * f * grow, fill(const [Color(0xFFFF6A00), Color(0xFFFFA51F), Color(0xFFFF8400)][i]));
  }

  /// The sign of a gift. The magnet is drawn by hand.
  void _sign(Canvas c, int kind, Offset p, double s, Color col) {
    if (kind != 4) return iconAt(c, _kinds[kind].$3, p, s, col);
    final r = s * .25, w = s * .19, o = p + Offset(0, s * .06);
    c.drawPath(
      Path()
        ..moveTo(o.dx - r, o.dy - s * .16)
        ..lineTo(o.dx - r, o.dy)
        ..arcToPoint(o + Offset(r, 0), radius: Radius.circular(r), clockwise: false)
        ..lineTo(o.dx + r, o.dy - s * .16),
      stroke(col, w, cap: StrokeCap.butt),
    );
    for (final x in [-r, r]) c.drawRect(Rect.fromCenter(center: o + Offset(x, -s * .29), width: w, height: s * .15), fill(col));
  }

  void _icon(Canvas c, Offset p, double r, int kind) {
    final col = _kinds[kind].$2;
    if (kind == 0) {
      c.drawCircle(p, r, fill(Colors.white));
      c.drawPath(starPath(p, r * .74, rot: -pi / 2 + sin(_clock * 2.4) * .25), fill(col));
      return;
    }
    c.drawCircle(p, r, fill(Colors.white));
    c.drawCircle(p, r * .86, fill(col));
    _sign(c, kind, p, r * 1.25, Colors.white);
  }

  void _paintItem(Canvas c, _Item i) {
    final p = _view(i.p + Offset(0, sin(_clock * 2 + i.p.dx) * 4));
    if (!_seen(i.p)) return;
    final k = backOut(i.age / .4), r = (i.kind == 0 ? 9.0 : 14.0) * _zoom * k;
    if (r <= 0) return;
    if (i.kind > 0) c.drawCircle(p, r * 1.35, fill(alpha(_kinds[i.kind].$2, .22)));
    _icon(c, p, r, i.kind);
  }

  void _paintPlane(Canvas c) {
    final n = _plane, z = _zoom, p = _view(_p), locked = !_fly && _planes[n].need > _bestEver;
    // Large while choosing, then as small as in the sky.
    final r = _half * z * _grow;
    for (var i = 1; i < _tips.length; i++) {
      final k = i / _tips.length, pen = stroke(alpha(Colors.white, .9 * k), (.3 + 1.1 * k) * z);
      c.drawLine(_view(_tips[i - 1].$1), _view(_tips[i].$1), pen);
      c.drawLine(_view(_tips[i - 1].$2), _view(_tips[i].$2), pen);
    }
    final slip = Offset(_slide * 90 * (_fly ? 0 : 1), 0) + Offset(sin(_deny * 45) * _deny * 22, 0), dim = locked || _safe > 0;
    c.save();
    c.translate(p.dx + slip.dx, p.dy);
    // See-through while locked, and for a moment after a hit.
    final show = dim ? .5 : 1.0, turn = _a + pi / 2;
    void own(VoidCallback draw) {
      c.save();
      c.rotate(turn);
      draw();
      c.restore();
    }

    if (!dim) own(() => SkyArt.fire(c, n, r, _clock, bank: _bank, power: _fly ? (_left[2] > 0 ? 1.9 : 1) : .55));
    var real = _fly && SkyArt.flying(c, n, r, turn, _bank, show: show);
    if (!real) own(() => real = SkyArt.large(c, n, r, show: show));
    if (!real) own(() => _drawPlane(c, n, r, bank: _bank, time: _clock, boost: _left[2] > 0));
    if (real) own(() => SkyArt.blades(c, n, r, _clock, bank: _bank));
    c.restore();
    if (_left[1] > 0) {
      final a = min(1.0, .35 + _left[1] / 3);
      c.drawCircle(p, 27 * z, fill(alpha(_kinds[1].$2, .2 * a)));
      c.drawCircle(p, 27 * z, stroke(alpha(Colors.white, .9 * a), 2.2 * z));
      c.drawArc(Rect.fromCircle(center: p, radius: 22 * z), -2.5, 1.1, false, stroke(alpha(Colors.white, .7 * a), 2.4 * z));
    }
    if (_left[4] > 0) {
      for (var i = 0; i < 2; i++) {
        final k = (_clock * .9 + i / 2) % 1;
        c.drawCircle(p, (70 - 45 * k) * z, stroke(alpha(_kinds[4].$2, .5 * k), 2 * z));
      }
    }
  }

  @override
  void paint(Canvas c) {
    final ink = _sky.$2, show = easeOut((time - .2) / .5);
    // Time, hearts and stars.
    final t = '${_air ~/ 60}:${(_air.floor() % 60).toString().padLeft(2, '0')}';
    textLeft(c, t, Offset(18 - 90 * (1 - show), 26), 26, ink);
    for (var i = 0; i < _maxL; i++) {
      if (_maxL > 1) iconAt(c, Icons.favorite_rounded, Offset(28 + i * 23.0 - 120 * (1 - show), 56), 21, i < _lives ? const Color(0xFFE0343A) : alpha(ink, .25));
    }
    final sx = size.width - 32 + 90 * (1 - show);
    _icon(c, Offset(sx, 26), 14, 0);
    text(c, '$_stars', Offset(sx - 26 - textWidth('$_stars', 26) / 2, 26), 26, ink);
    if (_fly) text(c, '$_score', Offset(size.width / 2, 30), 38, ink, scale: 1);
    // What is switched on, and for how long.
    var k = 0;
    for (var i = 1; i < 5; i++) {
      if (_left[i] <= 0) continue;
      final p = Offset(size.width - 32, 72 + k++ * 46.0), most = const <double>[0, 14, 4.5, 6, 11][i];
      c.drawCircle(p, 18, fill(alpha(Colors.white, .5)));
      c.drawArc(Rect.fromCircle(center: p, radius: 18), -pi / 2, 2 * pi * _left[i] / most, false, stroke(_kinds[i].$2, 4));
      _sign(c, i, p, 20, _kinds[i].$2);
    }
    // On a small screen the ring waits until the plane is chosen.
    if (!_dead && (_fly || size.height - 178 > _mid.dy + 190)) _paintStick(c, show);
    if (!_fly) _paintHangar(c, ink, show);
  }

  /// Marks for what is out of sight. They touch the edge of the screen.
  @override
  void paintOver(Canvas c, Rect screen) {
    if (!_fly || _dead) return;
    final me = _view(_p);
    Offset edge(Offset to, double r) {
      final d = to - me, box = screen.deflate(r);
      var k = 1.0;
      if (d.dx > 0) k = min(k, (box.right - me.dx) / d.dx);
      if (d.dx < 0) k = min(k, (box.left - me.dx) / d.dx);
      if (d.dy > 0) k = min(k, (box.bottom - me.dy) / d.dy);
      if (d.dy < 0) k = min(k, (box.top - me.dy) / d.dy);
      return me + d * k;
    }

    void arrow(Offset p, double a, double r, Color col) => c.drawPath(polygon([p + Offset.fromDirection(a, r), p + Offset.fromDirection(a + 2.35, r * .82), p + Offset.fromDirection(a - 2.35, r * .82)]), fill(col));

    final all = screen.deflate(2);
    // The nearest star and every gift.
    _Item? star;
    for (final i in _items) {
      if (all.contains(_view(i.p))) continue;
      if (i.kind == 0) {
        if (star == null || (i.p - _p).distance < (star.p - _p).distance) star = i;
      } else {
        _icon(c, edge(_view(i.p), 11.5), 11.5, i.kind);
      }
    }
    if (star != null && !_items.any((i) => i.kind == 0 && all.contains(_view(i.p)))) {
      final v = _view(star.p), p = edge(v, 9.5);
      c.drawCircle(p, 9.5, fill(_kinds[0].$2));
      arrow(p, (v - me).direction, 6, Colors.white);
    }
    for (final m in _missiles) {
      final v = _view(m.p);
      if (!m.live || m.fuel < 0 || all.contains(v)) continue;
      // It grows a little as the missile comes closer.
      final near = clamp01(1 - ((v - edge(v, 0)).distance - 10) / 330), r = 9.5 + near * 4, p = edge(v, r), a = (v - me).direction;
      c.drawCircle(p, r, fill(const Color(0xFFE0343A)));
      arrow(p, a, r * .62, Colors.white);
    }
  }

  void _paintStick(Canvas c, double show) {
    final idle = _finger == null, base = _base ?? Offset(size.width / 2, size.height - 106), on = idle ? .55 : 1.0;
    var d = (_thumbAt ?? base) - base;
    if (idle && !_fly) d = Offset(cos(_clock * 1.7), sin(_clock * 1.7)) * 26;
    final p = base + d, a = on * show;
    c.drawCircle(base, 72, fill(alpha(Colors.white, .1 * a)));
    c.drawCircle(base, 72, stroke(alpha(Colors.white, .5 * a), 3.4));
    c.drawCircle(p, 46, fill(alpha(Colors.white, .22 * a)));
    c.drawCircle(p, 46, stroke(alpha(Colors.white, .95 * a), 3));
    for (var i = 0; i < 4; i++) {
      final q = p + Offset.fromDirection(i * pi / 2, 32);
      c.drawPath(polygon([for (final k in const [0.0, 2.3, -2.3]) q + Offset.fromDirection(i * pi / 2 + k, 6)]), fill(alpha(Colors.white, .95 * a)));
    }
  }

  void _paintHangar(Canvas c, Color ink, double show) {
    final m = _view(_p), pl = _planes[_plane], open = pl.need <= _bestEver;
    for (final s in const [-1.0, 1.0]) {
      final p = Offset(m.dx + s * 122, m.dy);
      c.drawCircle(p + const Offset(0, 3), 24 * show, fill(const Color(0x22000000)));
      c.drawCircle(p, 24 * show, fill(Colors.white));
      iconAt(c, s < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, p, 34 * show, Pal.plum);
    }
    text(c, pl.name.toUpperCase(), Offset(size.width / 2, m.dy + 78), 25, alpha(ink, show));
    if (open) {
      text(c, pl.tell, Offset(size.width / 2, m.dy + 104), 15, alpha(ink, .75 * show), bold: false);
    } else {
      final s = 'Score ${pl.need} to unlock', w = textWidth(s, 14.5) + 50;
      rr(c, Rect.fromCenter(center: Offset(size.width / 2, m.dy + 107), width: w, height: 29), 15, alpha(const Color(0xFF5A2D1C), .85 * show));
      iconAt(c, Icons.lock_rounded, Offset(size.width / 2 - w / 2 + 19, m.dy + 107), 16, Pal.sun);
      text(c, s, Offset(size.width / 2 + 10, m.dy + 107), 14.5, Colors.white);
    }
    // One bar for speed, one for turning.
    for (final (i, (name, v)) in [('Speed', (pl.speed - .8) / .42), ('Turning', (pl.turn - .8) / .62)].indexed) {
      final y = m.dy + 138 + i * 20, x = size.width / 2;
      textLeft(c, name, Offset(x - 92, y), 13, alpha(ink, .85 * show));
      rr(c, Rect.fromLTWH(x - 20, y - 4.5, 112, 9), 5, alpha(Colors.white, .5 * show));
      rr(c, Rect.fromLTWH(x - 20, y - 4.5, 112 * clamp01(v), 9), 5, alpha(pl.color, show));
    }
    for (var i = 0; i < _planes.length; i++) {
      c.drawCircle(Offset(size.width / 2 + (i - 2.5) * 14, m.dy + 180), i == _plane ? 4.6 : 3, fill(alpha(i == _plane ? ink : Colors.white, .9 * show)));
    }
    if (open) text(c, 'Drag to take off', Offset(size.width / 2, max(size.height - 200, m.dy + 210)), 17, alpha(ink, (.6 + .4 * sin(_clock * 4)) * show));
  }
}

/// The plane slips out between two missiles.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * .95), z = k / 166, mid = Offset(s.width / 2, s.height * .6);
  const sky = Color(0xFF93E3DA);
  c.drawRect(Offset.zero & s, fill(sky));
  for (final (x, y, r, tone, form) in const [(-58.0, 44.0, 19.0, .2, 0), (62.0, -40.0, 17.0, .2, 1), (-150.0, -36.0, 24.0, .3, 1), (150.0, 36.0, 24.0, .3, 0), (46.0, 62.0, 24.0, .36, 1)]) {
    _cloud(c, mid + Offset(x, y) * z, r * z, form, fill(Color.lerp(sky, Colors.white, tone)!));
  }

  void missile(List<Offset> way, _Sort m) {
    final path = Path()..moveTo(mid.dx + way[0].dx * z, mid.dy + way[0].dy * z);
    path.cubicTo(mid.dx + way[1].dx * z, mid.dy + way[1].dy * z, mid.dx + way[2].dx * z, mid.dy + way[2].dy * z, mid.dx + way[3].dx * z, mid.dy + way[3].dy * z);
    final metric = path.computeMetrics().first;
    for (var d = metric.length - 27 * z; d > 0; d -= 12 * z) {
      final q = metric.getTangentForOffset(d)!, old = 1 - d / metric.length;
      c.drawLine(q.position - q.vector * 2.6 * z, q.position + q.vector * 2.6 * z, stroke(alpha(Colors.white, 1 - old * .6), (4.4 + old * 3) * z));
    }
    final e = metric.getTangentForOffset(metric.length)!;
    c.save();
    c.translate(e.position.dx, e.position.dy);
    if (!SkyArt.missileCard(c, m.slim ? 1 : 0, 3.5 * z)) {
      c.rotate(e.vector.direction);
      _drawMissile(c, m, 3.5 * z);
    }
    c.restore();
  }

  missile(const [Offset(-150, 34), Offset(-118, 78), Offset(-72, 84), Offset(-45, 40)], _sorts[0]);
  missile(const [Offset(150, 14), Offset(124, 68), Offset(84, 84), Offset(44, 48)], _sorts[2]);
  c.save();
  c.translate(mid.dx - 2 * z, mid.dy - 14 * z);
  c.rotate(.5);
  SkyArt.fire(c, 0, 49 * z, .012);
  c.rotate(-.5);
  if (!SkyArt.card(c, 49 * z)) {
    c.rotate(.5);
    _drawPlane(c, 0, 49 * z, time: .012);
  }
  c.restore();
  final st = mid + Offset(57, -36) * z;
  c.drawCircle(st, 12 * z, fill(Colors.white));
  c.drawPath(starPath(st, 9 * z), fill(const Color(0xFFFFA51F)));
}
