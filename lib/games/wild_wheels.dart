import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/zoo.dart';
import '../logic/physics.dart';
import '../logic/wheels.dart';

const wheelsDef = GameDef(
  id: 'wheels',
  title: 'Wild Wheels',
  color: Color(0xFF2D7FF0),
  card: Color(0xFF1FA2F5),
  ink: Colors.white,
  goal: 'Drive to the flag without breaking your car',
  howTo: [
    'Hold the right side to drive. Hold the left side to brake and go back.',
    'In the air, gas lifts the nose and brake pushes it down. Land on your wheels!',
    'If your roof hits the ground, the car breaks. Just try again, as often as you like.',
    'Fewer tries give more stars. Skip a level with a hint if you are stuck.',
  ],
  create: WheelsGame.new,
  thumb: _thumb,
  wide: true,
  tall: true,
);

/// The colors of one world.
class _World {
  const _World(this.sky0, this.sky1, this.far, this.near, this.topA, this.topB, this.front, this.back, this.things);
  final Color sky0, sky1, far, near, topA, topB, front, back;
  final String things;
}

const _worlds = [
  _World(Color(0xFF35B8FF), Color(0xFFD3F4FF), Color(0xFF8EE6F7), Color(0xFF1E9BE0), Color(0xFF9BE84F), Color(0xFF85DB3E), Color(0xFFC98752), Color(0xFFB57544), 'tree'),
  _World(Color(0xFFFF9F45), Color(0xFFFFF0C4), Color(0xFFFFE09A), Color(0xFFF0A54B), Color(0xFFFFD873), Color(0xFFFFCB55), Color(0xFFE9804A), Color(0xFFD66E3A), 'cactus'),
  _World(Color(0xFFFF8CC6), Color(0xFFFFEAF5), Color(0xFFFFCDE7), Color(0xFFFF7FBE), Color(0xFFFFFFFF), Color(0xFFFFDDEC), Color(0xFF9C6BFF), Color(0xFF8856F0), 'candy'),
  _World(Color(0xFF6AA8FF), Color(0xFFEAF5FF), Color(0xFFDCEEFF), Color(0xFF8DBDF2), Color(0xFFFFFFFF), Color(0xFFE3F0FF), Color(0xFF5E9BE6), Color(0xFF4C89D6), 'pine'),
  _World(Color(0xFF4B36B8), Color(0xFFFF9A7B), Color(0xFFD873B0), Color(0xFF3A2A8C), Color(0xFFFF8A5C), Color(0xFFFF7847), Color(0xFF6A3FC0), Color(0xFF5A32AB), 'city'),
  _World(Color(0xFF0FB9B1), Color(0xFFE2FFF2), Color(0xFFA9F5DE), Color(0xFF12A594), Color(0xFFFFE066), Color(0xFFFFD53D), Color(0xFFFF6B6B), Color(0xFFEB5757), 'palm'),
  _World(Color(0xFF2A1A52), Color(0xFFFF7A52), Color(0xFFFFB04A), Color(0xFFD9381E), Color(0xFF8C73A8), Color(0xFF7D6499), Color(0xFF4A3766), Color(0xFF3E2D58), 'volcano'),
  _World(Color(0xFF0B0E33), Color(0xFF51389E), Color(0xFF6C55C0), Color(0xFF1C1A54), Color(0xFFDDE2F7), Color(0xFFC9D0EC), Color(0xFF7E86BE), Color(0xFF6D75AE), 'space'),
];

class WheelsGame extends MiniGame {
  late Ride ride;
  late _World w;
  int _tries = 1;
  double _rest = 0, _crashAt = -1, _clock = 0, _cx = 0, _cy = 0, _shown = 0, _hitAt = 0;
  final _fingers = <int, bool>{};
  double _auto = 0;
  bool _done = false;
  final _dust = <_Dust>[];

  @override
  Color get bg => w.near;
  @override
  bool get darkBg => false;
  @override
  bool get realtime => true;
  @override
  bool get fullScreen => true;
  @override
  bool get multiTouch => true;
  @override
  double get introLength => .5;

  @override
  void start() {
    _begin();
    w = ride.world.gravity < 10 ? _worlds[7] : _worlds[((spec.level - 1) ~/ 3 + spec.diff.index * 2) % 7];
    _cx = ride.body.x + 1;
    _cy = ride.body.y;
  }

  void _begin() {
    ride = Ride.of(spec.diff.index, spec.level);
    _crashAt = -1;
    _rest = 0;
    _shown = 0;
    _dust.clear();
  }

  @override
  List<Chip2> chips() => [
        Chip2('Try', '$_tries', color: Pal.sun),
        if (ride.car.cargo > 0) Chip2('Melons', '${ride.carried}'),
      ];

  @override
  String? get headNote => ride.title;

  @override
  List<Tool> tools() => [Tool(Icons.skip_next_rounded, 'Skip', useHint, badge: '${host.hints}', color: Pal.sun)];

  /// Skips this level.
  @override
  bool hint() {
    if (over) return false;
    _done = true;
    after(.1, () => win(stars: 1, note: 'Level skipped'));
    return true;
  }

  /// For trying things out: drives by itself for a while.
  void autopilot() => _auto = 1;

  @override
  void onFinger(int id, Offset? p) {
    if (p == null) {
      _fingers.remove(id);
      return;
    }
    if (_crashAt >= 0 && _clock - _crashAt > .5 && !_fingers.containsKey(id)) _again();
    _fingers[id] = p.dx > size.width / 2;
  }

  void _again() {
    if (over) return;
    _tries++;
    _begin();
    sfx(Sfx.whoosh, volume: .6);
    refresh();
  }

  @override
  void update(double dt) {
    _clock += dt;
    _auto = max(0, _auto - dt);
    final right = _fingers.containsValue(true), left = _fingers.containsValue(false);
    var g = right == left ? 0.0 : (right ? 1.0 : -1.0);
    if (_auto > 0) {
      final b = ride.body;
      g = ride.grip == 0 && ride.air > .06
          ? (b.a + b.w * .25 > .12 ? 1 : (b.a + b.w * .25 < -.12 ? -1 : 0))
          : (ride.speed < 6 ? 1 : (ride.speed > 7.2 ? -1 : 0));
    }
    if (_done || over) g = ride.body.vx > .3 ? -1 : 0;
    if (!ready && !over) g = 0;
    ride.gas = g;
    _rest += min(dt, .05);
    const h = 1 / 120;
    final carried = ride.car.cargo > 0 ? ride.carried : 0;
    while (_rest >= h) {
      _rest -= h;
      final air = ride.air;
      ride.step(h);
      if (ride.air == 0 && air > .28 && _crashAt < 0 && _clock - _hitAt > .2) {
        _hitAt = _clock;
        sfx(Sfx.hit, volume: min(1, .3 + air * .5));
        buzz(0);
        for (final k in ride.wheels) _puff(k.x, k.y + k.shapes.first.r, 4);
      }
      if (_crashAt < 0 && ride.state == RideState.crashed) _crash();
    }
    if (ride.car.cargo > 0 && ride.carried != carried) refresh();
    if (ride.state == RideState.won && !_done) {
      _done = true;
      win(stars: _tries <= 2 ? 3 : (_tries <= 6 ? 2 : 1), note: '${ride.title} in $_tries ${_tries == 1 ? 'try' : 'tries'}');
    }
    if (_crashAt >= 0 && _clock - _crashAt > 1.7) _again();
    // Dust from turning wheels.
    if (_crashAt < 0 && ride.grip > 0 && g != 0 && rng.nextDouble() < dt * 22) {
      final k = ride.wheels[rng.nextInt(ride.wheels.length)];
      if ((k.w * k.shapes.first.r - ride.speed).abs() > .8) _puff(k.x, k.y + k.shapes.first.r, 1);
    }
    for (final d in _dust) {
      d.age += dt;
      d.x += d.vx * dt;
      d.y += d.vy * dt;
    }
    _dust.removeWhere((d) => d.age > d.life);
    final b = ride.body;
    if (_crashAt < 0) {
      _cx = approach(_cx, b.x + 1 + b.vx * .16, dt, 5);
      _cy = approach(_cy, b.y, dt, 4);
    }
    _shown = approach(_shown, clamp01(b.x / ride.finish), dt, 8);
  }

  void _puff(double x, double y, int n) {
    for (var i = 0; i < n; i++) {
      _dust.add(_Dust(x + (rng.nextDouble() - .5) * .4, y, (rng.nextDouble() - .5) * 2, -.5 - rng.nextDouble() * 1.2, .35 + rng.nextDouble() * .3, .1 + rng.nextDouble() * .12, .3 + rng.nextDouble() * 2));
    }
  }

  void _crash() {
    _crashAt = _clock;
    final sunk = ride.why.startsWith('You fell');
    ride.burst(rng);
    fx.shake(14);
    sfx(sunk ? Sfx.splash : Sfx.boom);
    sfx(Sfx.shatter, volume: .7);
    buzz(2);
    final p = _flat(ride.body.x, ride.body.y);
    if (!sunk) fx.ring(p, Colors.white, size: 90);
    fx.burst(p, Pal.sun, n: 22, speed: 260, size: 6);
    refresh();
  }

  // ---- The view: a camera in front of the road, a little above it ----

  double _s = 36;
  Offset _focus = Offset.zero, _eye = Offset.zero;
  static const _deep = 12.0;

  /// The eye in meters, on the plane of the near side of the road.
  double _ex = 0, _ey = 0;

  /// Size of the scenery; small on the menu, where the title needs the sky.
  double _small = 1;

  void _look() {
    _s = min(size.width / 9.3, size.height / 12.5) * (ride.car.length > 3.8 ? .88 : 1);
    _focus = Offset(size.width * .42, size.height * .6);
    _eye = Offset(size.width * .55, _focus.dy - 5.2 * _s);
    _ex = _cx - 1 + (_eye.dx - _focus.dx) / _s;
    _ey = _cy + (_eye.dy - _focus.dy) / _s;
  }

  Offset _flat(double x, double y) => Offset(_focus.dx + (x - _cx + 1) * _s, _focus.dy + (y - _cy) * _s);
  Offset _p(double x, double y, double z) {
    final f = _deep / (_deep + z), q = _flat(x, y);
    return Offset(_eye.dx + (q.dx - _eye.dx) * f, _eye.dy + (q.dy - _eye.dy) * f);
  }

  /// A flat shape pulled into the depth. Shows the sides that face the eye.
  void _prism(Canvas c, List<P> pts, double z0, double z1, Color col, {bool edge = true}) {
    final n = pts.length;
    var turn = 0.0;
    for (var i = 0; i < n; i++) {
      final a = pts[i], b = pts[(i + 1) % n];
      turn += a.$1 * b.$2 - a.$2 * b.$1;
    }
    final k = turn >= 0 ? 1.0 : -1.0;
    final near = [for (final p in pts) _p(p.$1, p.$2, z0)], far = [for (final p in pts) _p(p.$1, p.$2, z1)];
    final light = <(Offset, Offset)>[];
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n, a = pts[i], b = pts[j];
      final ex = b.$1 - a.$1, ey = b.$2 - a.$2, l = sqrt(ex * ex + ey * ey);
      if (l < 1e-6) continue;
      final nx = ey / l * k, ny = -ex / l * k;
      if ((_ex - a.$1) * nx + (_ey - a.$2) * ny <= 0) continue;
      final lit = -ny * .24 - nx * .07 - (ny > -.3 ? .1 : 0);
      c.drawPath(polygon([near[i], near[j], far[j], far[i]]), fill(shade(col, lit)));
      if (ny < -.5) light.add((near[i], near[j]));
    }
    c.drawPath(polygon(near), fill(col));
    if (edge) for (final (a, b) in light) c.drawLine(a, b, stroke(alpha(Colors.white, .45), _s * .035));
  }

  /// A round bar lying across the road.
  void _drum(Canvas c, double x, double y, double r, double z0, double z1, Color side) {
    final a = _p(x, y, z0), b = _p(x, y, z1), ra = r * _s, rb = ra * (_deep + z0) / (_deep + z1) * 1.0, d = b - a, l = d.distance;
    final fa = ra * _deep / (_deep + z0);
    final paint = fill(side);
    c.drawCircle(b, rb * _deep / (_deep + z0), paint);
    if (l > .5) {
      final n = Offset(-d.dy, d.dx) / l;
      c.drawPath(polygon([a + n * fa, b + n * rb * _deep / (_deep + z0), b - n * rb * _deep / (_deep + z0), a - n * fa]), paint);
    }
    c.drawCircle(a, fa, paint);
  }

  @override
  void paintWorld(Canvas c, Rect screen) {
    _look();
    _paintSky(c, screen);
    c.save();
    c.clipRect(screen);
    _paintThings(c, screen);
    _paintGround(c, screen);
    _paintBodies(c, screen);
    _paintDust(c);
    // Everything deep below fades away.
    final fade = Rect.fromLTRB(screen.left, screen.bottom - screen.height * .2, screen.right, screen.bottom);
    c.drawRect(fade, Paint()..shader = ui.Gradient.linear(fade.topCenter, fade.bottomCenter, [alpha(w.near, 0), alpha(w.near, .85)]));
    c.restore();
  }

  void _paintSky(Canvas c, Rect r) {
    final h = _eye.dy.clamp(r.top + 10, r.bottom - 10);
    c.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topCenter, Offset(r.center.dx, h), [w.sky0, w.sky1]));
    c.drawRect(Rect.fromLTRB(r.left, h, r.right, r.bottom), Paint()..shader = ui.Gradient.linear(Offset(0, h), r.bottomCenter, [w.far, Color.lerp(w.far, w.near, .8)!, w.near], const [0, .55, 1]));
    if (w.things == 'space') {
      for (var i = 0; i < 46; i++) {
        final x = (i * 97.3 - _cx * 2) % r.width, y = r.top + (i * 53.7) % max(40, h - r.top);
        c.drawCircle(Offset(r.left + x, y), 1 + (i % 3) * .6, fill(alpha(Colors.white, .5 + .4 * sin(_clock * 2 + i))));
      }
    } else if (_small == 1) {
      // The sun.
      final sun = Offset(r.left + r.width * .8, r.top + (h - r.top) * .45);
      for (final (k, a) in const [(1.9, .14), (1.45, .2), (1.0, .95)]) c.drawCircle(sun, r.shortestSide * .075 * k, fill(alpha(const Color(0xFFFFF7D6), a)));
    }
  }

  static double _rnd(int i) {
    final v = sin(i * 127.1 + 11.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// Blocky scenery far behind the road.
  void _paintThings(Canvas c, Rect r) {
    final base = (7.5 + _cy * .15) * (_small < 1 ? .45 : 1);
    // Clouds.
    if (w.things != 'space' && _small == 1) {
      const z = 46.0, gap = 17.0;
      final f = (_deep + z) / _deep, from = ((_ex - r.width / _s * f * .6) / gap).floor(), to = ((_ex + r.width / _s * f * .6) / gap).ceil();
      for (var i = from; i <= to; i++) {
        final x = i * gap + _rnd(i) * 9 + (_clock * .25) % gap, y = _ey - 9 - _rnd(i + 50) * 15, k = 1.3 + _rnd(i + 9) * 1.3;
        for (final (dx, dy, w0, h0) in const [(-2.0, 0.0, 5.2, 1.5), (-.6, -1.1, 2.8, 1.3)]) {
          final a = _p(x + dx * k, y + dy * k, z), b = _p(x + (dx + w0) * k, y + (dy + h0) * k, z);
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromPoints(a, b), Radius.circular((b.dy - a.dy) * .45)), fill(alpha(Colors.white, w.things == 'volcano' ? .16 : .75)));
        }
      }
    }
    for (final (z, gap, big) in const [(34.0, 7.0, 1.7), (19.0, 5.2, 1.0)]) {
      final f = (_deep + z) / _deep, span = r.width / _s * f * .62;
      final from = ((_ex - span) / gap).floor() - 1, to = ((_ex + span) / gap).ceil() + 1;
      // From the sides to the middle, so that the sides overlap rightly.
      final order = [for (var i = from; i <= to; i++) i]..sort((a, b) => (b * gap - _ex).abs().compareTo((a * gap - _ex).abs()));
      for (final i in order) {
        final n = i * 7 + z.toInt();
        if (_rnd(n) < .18) continue;
        _thing(c, i * gap + _rnd(n + 1) * gap * .5, base + z * .12, z, big * (.75 + _rnd(n + 2) * .7) * _small, n);
      }
    }
  }

  void _thing(Canvas c, double x, double y, double z, double k, int n) {
    final fog = z > 25 ? .5 : .2;
    Color f(int v) => Color.lerp(Color(v), w.far, fog)!;
    void box(double x0, double y0, double x1, double y1, int col, [double d = 1]) =>
        _prism(c, [(x + x0 * k, y + y0 * k), (x + x1 * k, y + y0 * k), (x + x1 * k, y + y1 * k), (x + x0 * k, y + y1 * k)], z - d * k, z + d * k, f(col), edge: false);
    void tri(double a, double top, double b, int col) => _prism(c, [(x + a * k, y), (x + (a + b) / 2 * k, y + top * k), (x + b * k, y)], z - k, z + k, f(col), edge: false);
    switch (w.things) {
      case 'tree':
        box(-.35, -2.2, .35, .2, 0xFFA86B3C, .35);
        box(-1.5, -4.6, 1.5, -2.0, n.isEven ? 0xFF3FBF5A : 0xFF56CE4A, 1.4);
        box(-1.0, -5.9, 1.0, -4.6, n.isEven ? 0xFF57D06B : 0xFF74DE5E, .95);
      case 'pine':
        box(-.3, -1.4, .3, .2, 0xFF8A5B3C, .3);
        for (var i = 0; i < 3; i++) _prism(c, [(x - (1.7 - i * .4) * k, y - (1.2 + i * 1.4) * k), (x, y - (3.6 + i * 1.5) * k), (x + (1.7 - i * .4) * k, y - (1.2 + i * 1.4) * k)], z - .8 * k, z + .8 * k, f(i == 2 ? 0xFFF4FAFF : (i == 1 ? 0xFF3DAE8B : 0xFF2F9A7C)), edge: false);
      case 'cactus':
        if (n % 3 == 0) {
          tri(-4, -5.2, 4, 0xFFF2A65A);
        } else {
          box(-.45, -4.2, .45, .2, 0xFF4CBF6B, .45);
          box(-1.5, -2.5, -.45, -1.9, 0xFF4CBF6B, .35);
          box(-1.5, -3.5, -.95, -1.9, 0xFF5CCC79, .35);
          box(.45, -3.0, 1.4, -2.4, 0xFF4CBF6B, .35);
          box(.9, -3.9, 1.4, -2.4, 0xFF5CCC79, .35);
        }
      case 'candy':
        box(-.15, -3.4, .15, .2, 0xFFFFFFFF, .15);
        final cols = [0xFFFF5C93, 0xFF7C5CFF, 0xFF29C7E8, 0xFFFFB020], a = _p(x, y - 4.4 * k, z), q = 1.45 * k * _s * _deep / (_deep + z);
        for (final (m, col) in [(1.0, cols[n.abs() % 4]), (.7, 0xFFFFFFFF), (.42, cols[n.abs() % 4])]) c.drawCircle(a, q * m, fill(f(col)));
      case 'city':
        final h = 4.0 + _rnd(n + 5) * 6, col = const [0xFF6C4FD0, 0xFF8A56D8, 0xFF5540B4, 0xFFB25CC8][n.abs() % 4];
        box(-1.5, -h, 1.5, .3, col, 1.3);
        final lit = fill(f(0xFFFFE08A));
        for (var j = 0; j < (h * 1.1).floor(); j++) {
          for (var i = 0; i < 3; i++) {
            if (_rnd(n * 31 + j * 7 + i) < .35) continue;
            c.drawRect(Rect.fromPoints(_p(x + (-1.1 + i * .85) * k, y - (h - .5 - j * .85) * k, z - 1.3 * k), _p(x + (-.65 + i * .85) * k, y - (h - 1.0 - j * .85) * k, z - 1.3 * k)), lit);
          }
        }
      case 'palm':
        for (var i = 0; i < 5; i++) box(-.25 + i * i * .05, -(i + 1) * .95, .25 + i * i * .05, -i * .95 + .05, i.isEven ? 0xFFC98752 : 0xFFB57544, .25);
        for (final (a, l) in const [(-2.9, 2.3), (-2.4, 2.0), (-.25, 2.3), (-.75, 2.0), (.35, 1.7), (2.8, 1.7)]) {
          final px = x + 1.0 * k, py = y - 4.8 * k, ex = px + cos(a) * l * k, ey = py + sin(a) * l * .8 * k + .5 * k;
          _prism(c, [(px, py - .25 * k), (ex, ey), (px, py + .25 * k)], z - .4 * k, z + .4 * k, f(0xFF2FC57B), edge: false);
        }
      case 'volcano':
        if (n % 4 == 0) {
          _prism(c, [(x - 4.5 * k, y), (x - 1.2 * k, y - 6 * k), (x + 1.2 * k, y - 6 * k), (x + 4.5 * k, y)], z - 2 * k, z + 2 * k, f(0xFF5B3A5E), edge: false);
          _prism(c, [(x - 1.2 * k, y - 6 * k), (x + 1.2 * k, y - 6 * k), (x + .9 * k, y - 4.6 * k), (x + .1 * k, y - 5.2 * k), (x - .7 * k, y - 4.3 * k)], z - 2.02 * k, z - 2 * k, f(0xFFFF8A2B), edge: false);
        } else {
          tri(-1.4, -3.6, 1.0, 0xFF6E4A78);
          tri(-.2, -2.4, 1.8, 0xFF7F5889);
        }
      case 'space':
        if (n % 5 == 0) {
          final a = _p(x, y - 11 * k, z), q = 2.2 * k * _s * _deep / (_deep + z);
          c.drawCircle(a, q, fill(f(n.isEven ? 0xFFFFB36B : 0xFF6BE3FF)));
          c.save();
          c.translate(a.dx, a.dy);
          c.rotate(-.3);
          c.drawOval(Rect.fromCenter(center: Offset.zero, width: q * 3.4, height: q * .8), stroke(f(0xFFFFFFFF), q * .14));
          c.restore();
        } else {
          tri(-1.8, -2.2, 1.8, 0xFF8F95CF);
        }
    }
  }

  void _paintGround(Canvas c, Rect r) {
    final x0 = _cx - 1 - _focus.dx / _s - 3 + r.left / _s, x1 = x0 + r.width / _s + 8, deep = _cy + r.height / _s + 6;
    for (final (g, line) in ride.grounds.indexed) {
      if (line.last.$1 < x0 - 2 || line.first.$1 > x1 + 2) continue;
      final ice = ride.kinds[g] == 'ice';
      final a = ice ? const Color(0xFFCFF4FF) : w.topA, b = ice ? const Color(0xFFB4EAFC) : w.topB;
      final front = ice ? const Color(0xFF7CCBEF) : w.front, back = ice ? const Color(0xFF69BCE3) : w.back;
      // The ends of this piece of road.
      for (final (p, s) in [(line.first, -1.0), (line.last, 1.0)]) {
        if ((_ex - p.$1) * s <= 0) continue;
        c.drawPath(polygon([_p(p.$1, p.$2, 0), _p(p.$1, p.$2, roadWidth), _p(p.$1, deep, roadWidth), _p(p.$1, deep, 0)]), fill(shade(front, -.28)));
        c.drawPath(polygon([_p(p.$1, p.$2, 0), _p(p.$1, p.$2, roadWidth), _p(p.$1, p.$2 + .3, roadWidth), _p(p.$1, p.$2 + .3, 0)]), fill(shade(b, -.3)));
      }
      // The surface, in tiles.
      final even = Path(), odd = Path(), steep = Path(), edge = Path();
      const rows = 3;
      var started = false;
      for (var i = 0; i + 1 < line.length; i++) {
        final p = line[i], q = line[i + 1];
        if (q.$1 < x0 || p.$1 > x1) continue;
        var u = p.$1;
        while (u < q.$1 - 1e-6) {
          final v = min(q.$1, (u + 1e-6).floorToDouble() + 1), dx = q.$1 - p.$1;
          final yu = p.$2 + (q.$2 - p.$2) * (u - p.$1) / dx, yv = p.$2 + (q.$2 - p.$2) * (v - p.$1) / dx;
          final s0 = _p(u, yu, 0), s1 = _p(v, yv, 0);
          started ? edge.lineTo(s0.dx, s0.dy) : edge.moveTo(s0.dx, s0.dy);
          edge.lineTo(s1.dx, s1.dy);
          started = true;
          if ((_ex - u) * (yv - yu) - (_ey - yu) * (v - u) > 0) {
            for (var k = 0; k < rows; k++) {
              final z0 = k * roadWidth / rows, z1 = (k + 1) * roadWidth / rows;
              final into = (q.$2 - p.$2).abs() > dx * 3 ? steep : ((u.floor() + k).isEven ? even : odd);
              into.addPolygon([_p(u, yu, z0), _p(v, yv, z0), _p(v, yv, z1), _p(u, yu, z1)], true);
            }
          }
          u = v;
        }
      }
      c.drawPath(steep, fill(shade(b, -.18)));
      c.drawPath(even, fill(a));
      c.drawPath(even, stroke(a, .7));
      c.drawPath(odd, fill(b));
      // The near side: a colored rim over blocks of earth.
      final near = [for (final p in line) if (p.$1 > x0 - 6 && p.$1 < x1 + 6) p];
      if (near.length < 2) continue;
      final body = polygon([for (final p in near) _flat(p.$1, p.$2), _flat(near.last.$1, deep), _flat(near.first.$1, deep)]);
      c.drawPath(body, fill(front));
      c.save();
      c.clipPath(body);
      final blocks = Path();
      for (var x = (x0 / 1.4).floor(); x < x1 / 1.4; x++) {
        for (var y = ((_cy - 6) / 1.4).floor(); y < deep / 1.4; y++) {
          if ((x + y).isEven) blocks.addRect(Rect.fromPoints(_flat(x * 1.4, y * 1.4), _flat((x + 1) * 1.4, (y + 1) * 1.4)));
        }
      }
      c.drawPath(blocks, fill(back));
      c.restore();
      c.drawPath(polygon([for (final p in near) _flat(p.$1, p.$2), for (final p in near.reversed) _flat(p.$1, p.$2 + .3)]), fill(shade(b, -.13)));
      c.drawPath(edge, stroke(alpha(Colors.white, .5), _s * .045)..strokeJoin = StrokeJoin.round);
    }
    _paintFinish(c, false);
  }

  double? _roadAt(double x) {
    for (final g in ride.grounds) {
      if (x < g.first.$1 || x > g.last.$1) continue;
      for (var i = 0; i + 1 < g.length; i++) {
        final a = g[i], b = g[i + 1];
        if (x >= a.$1 && x <= b.$1) return a.$2 + (b.$2 - a.$2) * (x - a.$1) / max(1e-6, b.$1 - a.$1);
      }
    }
    return null;
  }

  void _shadow(Canvas c, double x, double y, double half, double z0, double z1) {
    Offset? a, b;
    for (var i = 0; i < 4; i++) {
      final u = x - half + half * i / 2, v = u + half / 2, yu = _roadAt(u), yv = _roadAt(v);
      if (yu == null || yv == null || yu < y - .2 || (yu - yv).abs() > 1) continue;
      final k = clamp01(1 - (yu - y) / 4.5);
      a = _p(u, yu, z0);
      b = _p(v, yv, z0);
      c.drawPath(polygon([a, b, _p(v, yv, z1), _p(u, yu, z1)]), fill(alpha(const Color(0xFF14213D), .26 * k)));
    }
  }

  void _paintFinish(Canvas c, bool near) {
    final x = ride.finish, y = ride.finishY;
    if ((x - _cx).abs() > 16) return;
    if (!near) {
      for (var i = 0; i < 4; i++) {
        for (var k = 0; k < 6; k++) {
          final x0 = x + i * .4, z0 = k * roadWidth / 6, z1 = (k + 1) * roadWidth / 6;
          c.drawPath(polygon([_p(x0, y, z0), _p(x0 + .4, y, z0), _p(x0 + .4, y, z1), _p(x0, y, z1)]), fill((i + k).isEven ? Colors.white : const Color(0xFF2B2F4A)));
        }
      }
    }
    final z = near ? -.05 : roadWidth - .15;
    _prism(c, [(x + .68, y - 3.3), (x + .84, y - 3.3), (x + .84, y + .02), (x + .68, y + .02)], z, z + .18, Colors.white);
    _prism(c, [(x + .62, y - 3.46), (x + .9, y - 3.46), (x + .9, y - 3.28), (x + .62, y - 3.28)], z - .05, z + .23, Pal.sun);
    // A waving flag.
    for (var i = 0; i < 6; i++) {
      for (var k = 0; k < 4; k++) {
        double wave(double u) => sin(_clock * 5 - u * 4) * .07 * u;
        final u0 = i * .25, u1 = u0 + .25, v0 = y - 3.2 + k * .24, v1 = v0 + .24;
        c.drawPath(polygon([_p(x + .84 + u0, v0 + wave(u0), z + .09), _p(x + .84 + u1, v0 + wave(u1), z + .09), _p(x + .84 + u1, v1 + wave(u1), z + .09), _p(x + .84 + u0, v1 + wave(u0), z + .09)]),
            fill((i + k).isEven ? const Color(0xFF2B2F4A) : Colors.white));
      }
    }
  }

  List<P> _place(Body b, List<P> pts) {
    final k = cos(b.a), s = sin(b.a);
    return [for (final (x, y) in pts) (b.x + x * k - y * s, b.y + x * s + y * k)];
  }

  void _paintBodies(Canvas c, Rect r) {
    final x0 = _cx - r.width / _s * .75 - 4, x1 = _cx + r.width / _s * .9 + 4;
    final posts = shade(w.front, -.35);
    for (final (x, y, top) in ride.posts) {
      if (x < x0 || x > x1) continue;
      _prism(c, [(x - .14, top - .2), (x + .14, top - .2), (x + .14, y), (x - .14, y)], roadWidth - .15, roadWidth + .15, posts);
    }
    void ropes(double z) {
      for (final (a, ya, b, yb) in ride.ropes) {
        if (b < x0 || a > x1) continue;
        for (final (x, y) in [(a - .1, ya), (b + .1, yb)]) _prism(c, [(x - .09, y - 1.0), (x + .09, y - 1.0), (x + .09, y), (x - .09, y)], z - .08, z + .08, const Color(0xFF8A5B3C));
        final p = _p(a - .1, ya - .9, z), q = _p(b + .1, yb - .9, z), m = _p((a + b) / 2, (ya + yb) / 2 + .35, z);
        c.drawPath(Path()..moveTo(p.dx, p.dy)..quadraticBezierTo(m.dx, m.dy, q.dx, q.dy), stroke(const Color(0xFF8A5B3C), _s * .07));
      }
    }

    ropes(roadWidth - .1);
    final crashed = _crashAt >= 0;
    final list = [
      for (final b in ride.world.bodies)
        if (b.look is Look && b.maxX > x0 && b.minX < x1 && !const {'ground', 'ice', 'moon', 'none'}.contains((b.look as Look).kind)) b
    ]..sort((a, b) => _far(b).compareTo(_far(a)));
    final wheel = <Body>[], cars = <Body>[], cargo = <Body>[];
    for (final b in list) {
      final kind = (b.look as Look).kind;
      if (kind == 'wheel') {
        wheel.add(b);
      } else if (kind == 'car') {
        cars.add(b);
      } else if (kind == 'melon') {
        cargo.add(b);
      } else if (!crashed || (kind != 'bit' && kind != 'head')) {
        if (b.im > 0 && b.y > -50) _shadow(c, b.x, b.y, min(1.2, (b.maxX - b.minX) / 2), (b.look as Look).z0, (b.look as Look).z1);
        _paintBody(c, b);
      }
    }
    for (final b in cars) _shadow(c, b.x, b.y, (b.maxX - b.minX) * .48, .5, 2.8);
    for (final b in wheel) _wheel(c, b, 2.3, 2.92);
    for (final b in cars) _car(c, b, cargo, wheel);
    if (crashed) {
      for (final b in cargo) _paintBody(c, b);
      for (final b in list) if (const {'bit', 'head'}.contains((b.look as Look).kind)) _paintBody(c, b);
    }
    for (final b in wheel) _wheel(c, b, .26, .88);
    ropes(.1);
    _paintFinish(c, true);
  }

  double _far(Body b) {
    final dx = _ex.clamp(b.minX, b.maxX) - _ex, dy = _ey.clamp(b.minY, b.maxY) - _ey;
    return dx * dx + dy * dy;
  }

  void _paintBody(Canvas c, Body b) {
    final k = b.look as Look;
    switch (k.kind) {
      case 'ball' || 'melon' || 'head':
        final z = (k.z0 + k.z1) / 2, p = _p(b.x, b.y, z), r = k.size * _s * _deep / (_deep + z);
        if (k.kind == 'head') {
          c.save();
          c.translate(p.dx, p.dy);
          c.rotate(b.a);
          zooHead(c, Offset.zero, r, ride.car.driver, pose: const ZooPose(joy: 0));
          c.restore();
          return;
        }
        final col = k.kind == 'melon' ? const Color(0xFF3DBB57) : Color(k.color);
        c.drawCircle(p, r, Paint()..shader = ui.Gradient.radial(p - Offset(r * .35, r * .45), r * 1.5, [shade(col, .3), col, shade(col, -.3)], const [0, .5, 1]));
        if (k.kind == 'melon') {
          for (var i = 0; i < 3; i++) c.drawLine(p + Offset.fromDirection(b.a + i * pi / 3, r * .86), p - Offset.fromDirection(b.a + i * pi / 3, r * .86), stroke(const Color(0xFF1F8A3D), r * .16));
        } else {
          c.drawArc(Rect.fromCircle(center: p, radius: r * .62), b.a, 1.4, false, stroke(alpha(Colors.white, .55), r * .2));
        }
        c.drawCircle(p - Offset(r * .35, r * .42), r * .16, fill(alpha(Colors.white, .8)));
      case 'roller' || 'drum' || 'boulder':
        final col = Color(k.color), r = k.size;
        _drum(c, b.x, b.y, r, k.z0, k.z1, shade(col, .12));
        // Lines on the round side show that it turns.
        final n = k.kind == 'drum' ? 16 : 6;
        for (var i = 0; i < n; i++) {
          final a = b.a + i * 2 * pi / n, x = b.x + cos(a) * r, y = b.y + sin(a) * r;
          if ((_ex - x) * cos(a) + (_ey - y) * sin(a) <= 0) continue;
          if (k.kind != 'boulder') c.drawLine(_p(x, y, k.z0), _p(x, y, k.z1), stroke(shade(col, -.16), _s * .07, cap: StrokeCap.butt));
        }
        final p = _p(b.x, b.y, k.z0), q = r * _s * _deep / (_deep + k.z0);
        c.drawCircle(p, q, fill(col));
        if (k.kind == 'boulder') {
          for (final (a, d, m) in const [(.3, .5, .2), (2.1, .55, .26), (4.0, .45, .17), (5.2, .65, .14), (1.2, .2, .13)]) c.drawCircle(p + Offset.fromDirection(b.a + a, q * d), q * m, fill(shade(col, -.16)));
          c.drawCircle(p, q * .96, stroke(alpha(Colors.white, .25), q * .07));
        } else {
          c.drawCircle(p, q * .8, fill(shade(col, -.14)));
          for (var i = 0; i < (k.kind == 'drum' ? 8 : 4); i++) {
            final a = b.a + i * 2 * pi / (k.kind == 'drum' ? 8 : 4);
            c.drawLine(p, p + Offset.fromDirection(a, q * .74), stroke(shade(col, .2), q * .12));
          }
          c.drawCircle(p, q * .24, fill(Colors.white));
          c.drawCircle(p, q * .12, fill(shade(col, -.3)));
        }
      case 'mill' || 'hammer':
        // The bar from the far post to the near end.
        _drum(c, b.x, b.y, .12, .45, roadWidth, const Color(0xFF9AA3B5));
        for (final g in k.blocks) _prism(c, _place(b, g.pts), g.z0, g.z1, Color(g.color));
        final p = _p(b.x, b.y, .42);
        c.drawCircle(p, _s * .22, fill(Pal.sun));
        c.drawCircle(p, _s * .1, fill(const Color(0xFF8A5A00)));
      case 'belt':
        final g = k.blocks.first;
        _prism(c, _place(b, g.pts), g.z0, g.z1, Color(g.color));
        final l = b.maxX - b.minX, s = b.belt.sign;
        for (var i = 0; i < 6; i++) {
          final x = b.minX + .35 + ((i / 6 + _clock * b.belt / l) % 1) * (l - .7), y = b.minY;
          for (final z in const [.7, 1.9]) {
            c.drawPath(polygon([_p(x - .16 * s, y, z), _p(x + .16 * s, y, z + .32), _p(x - .16 * s, y, z + .64), _p(x - .0 * s, y, z + .32)]), fill(Pal.sun));
          }
        }
        for (var i = 0; i < 5; i++) {
          final p = _p(b.minX + .3 + i * (l - .6) / 4, b.y, g.z0);
          c.drawCircle(p, _s * .14, fill(shade(Color(g.color), .35)));
          c.drawLine(p, p + Offset.fromDirection(_clock * b.belt * 4, _s * .12), stroke(shade(Color(g.color), -.3), 2));
        }
      case 'tramp':
        final g = k.blocks.first, low = b.maxY;
        for (final z in const [2.7, .3]) {
          for (var i = 0; i < 5; i++) {
            final x = b.minX + .5 + i * (b.maxX - b.minX - 1) / 4;
            final path = Path();
            for (var j = 0; j <= 6; j++) {
              final p = _p(x + (j.isEven ? -.16 : .16), low + j * .16, z);
              j == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
            }
            c.drawPath(path, stroke(const Color(0xFF9AA3B5), _s * .06)..strokeJoin = StrokeJoin.round);
          }
          if (z > 1) _prism(c, _place(b, g.pts), g.z0, g.z1, Color(g.color));
        }
        for (final z in const [.5, 1.4, 2.3]) c.drawPath(polygon([_p(b.minX + .2, b.minY, z), _p(b.maxX - .2, b.minY, z), _p(b.maxX - .2, b.minY, z + .35), _p(b.minX + .2, b.minY, z + .35)]), fill(alpha(Colors.white, .55)));
      default:
        for (final g in k.blocks) {
          final pts = _place(b, g.pts);
          _prism(c, pts, g.z0, g.z1, Color(g.color));
          if (k.kind == 'crate' || k.kind == 'tile') {
            final q = [for (final p in pts) _p(p.$1, p.$2, g.z0)], m = q.fold(Offset.zero, (a, e) => a + e) / 4.0;
            final inner = [for (final e in q) m + (e - m) * .72];
            if (k.kind == 'crate') {
              c.drawPath(polygon(inner), fill(shade(Color(g.color), -.12)));
              c.drawLine(inner[0], inner[2], stroke(Color(g.color), _s * .09));
            }
          } else if (k.kind == 'lift') {
            final y = b.minY;
            for (var i = 0; i < 4; i++) {
              final x = b.minX + .4 + i * (b.maxX - b.minX - .8) / 3;
              c.drawPath(polygon([_p(x - .18, y, 1.3), _p(x + .18, y, 1.3), _p(x + .18, y, 1.9), _p(x - .18, y, 1.9)]), fill(alpha(Colors.white, .5)));
            }
          }
        }
    }
  }

  void _wheel(Canvas c, Body b, double z0, double z1) {
    final r = b.shapes.first.r;
    _drum(c, b.x, b.y, r, z0, z1, const Color(0xFF1E2238));
    final p = _p(b.x, b.y, z0), q = r * _s * _deep / (_deep + z0);
    final lug = fill(const Color(0xFF3A4063)), n = r > .5 ? 12 : 10;
    for (var i = 0; i < n; i++) {
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(b.a + i * 2 * pi / n);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(q * .93, 0), width: q * .2, height: q * .3), Radius.circular(q * .05)), lug);
      c.restore();
    }
    c.drawCircle(p, q * .84, fill(const Color(0xFF2B2F4A)));
    c.drawCircle(p, q * .58, fill(const Color(0xFFC3CADB)));
    c.drawCircle(p, q * .5, fill(const Color(0xFFF1F4FB)));
    for (var i = 0; i < 5; i++) c.drawCircle(p + Offset.fromDirection(b.a + i * 2 * pi / 5, q * .32), q * .085, fill(const Color(0xFF7B849F)));
    c.drawCircle(p, q * .15, fill(Pal.sun));
    c.drawArc(Rect.fromCircle(center: p, radius: q * .72), -2.5, 1.0, false, stroke(alpha(Colors.white, .28), q * .08));
  }

  void _car(Canvas c, Body b, List<Body> cargo, List<Body> wheels) {
    final k = b.look as Look, main = b == ride.body;
    bool close(Block g) => !g.flat && g.z1 < .9;
    for (final g in k.blocks) if (!g.flat && !close(g)) _prism(c, _place(b, g.pts), g.z0, g.z1, Color(g.color));
    if (main) for (final m in cargo) _paintBody(c, m);
    for (final g in k.blocks) if (close(g)) _prism(c, _place(b, g.pts), g.z0, g.z1, Color(g.color));
    void flats(bool glass) {
      for (final g in k.blocks) {
        if (!g.flat || (g.color == 0xFF8FE3FF) != glass) continue;
        final q = [for (final (x, y) in _place(b, g.pts)) _p(x, y, g.z0)];
        c.drawPath(polygon(q), fill(Color(g.color))..strokeJoin = StrokeJoin.round);
      }
    }

    flats(true);
    if (main) {
      final (hx, hy) = b.at(ride.car.head.$1 - ride.shiftX, ride.car.head.$2 - ride.shiftY);
      final p = _p(hx, hy, .7);
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(b.a);
      zooHead(c, Offset.zero, ride.car.head.$3 * _s * 1.05, ride.car.driver, pose: ZooPose(look: const Offset(1, 0), joy: _done ? 1 : (ride.air > .3 ? .8 : 0)));
      c.restore();
    }
    flats(false);
  }

  void _paintDust(Canvas c) {
    for (final d in _dust) {
      final k = d.age / d.life;
      c.drawCircle(_p(d.x, d.y, d.z), d.r * _s * (.6 + k), fill(alpha(Colors.white, .6 * (1 - k))));
    }
  }

  // ---- On top: progress, name and pedals ----

  @override
  void paint(Canvas c) {
    _look();
    final show = easeOut((time - .2) / .5);
    // How far is it?
    final bar = Rect.fromLTWH(size.width * .2, 8, size.width * .6, 10);
    rr(c, bar.inflate(4), 9, alpha(Colors.white, .5 * show));
    rr(c, bar.inflate(2), 7, alpha(Pal.ink, .6 * show));
    if (_shown > .01) rr(c, Rect.fromLTWH(bar.left, bar.top, max(10, bar.width * _shown), bar.height), 5, alpha(Pal.sun, show));
    c.drawCircle(Offset(bar.left + bar.width * _shown, bar.center.dy), 9, fill(alpha(Colors.white, show)));
    c.drawCircle(Offset(bar.left + bar.width * _shown, bar.center.dy), 6, fill(alpha(Pal.red2, show)));
    _pedal(c, Offset(62, size.height - 62 + (1 - show) * 160), false);
    _pedal(c, Offset(size.width - 62, size.height - 62 + (1 - show) * 160), true);
    final intro = _tries == 1 && time < 2.4;
    if (intro || _crashAt >= 0) {
      final k = intro ? min(easeOut((time - .3) / .3), 1 - easeOut((time - 2.0) / .4)) : easeOut((_clock - _crashAt - .25) / .2);
      _plate(c, intro ? ride.title : ride.why, Offset(size.width / 2, size.height * .2), intro ? 25 : 19, intro ? Pal.ink : const Color(0xFFD9363E), k);
    }
  }

  void _plate(Canvas c, String s, Offset p, double fs, Color col, double k) {
    if (k <= .02) return;
    final tw = min(size.width - 40, textWidth(s, fs) + fs * 1.5), h = fs * 1.9;
    at(c, p, .8 + .2 * k, () {
      rr(c, Rect.fromCenter(center: const Offset(0, 4), width: tw, height: h), h / 2, alpha(shade(col, -.35), k));
      rr(c, Rect.fromCenter(center: Offset.zero, width: tw, height: h), h / 2, alpha(col, k));
      text(c, s, Offset.zero, fs, alpha(Colors.white, k));
    });
  }

  void _pedal(Canvas c, Offset p, bool right) {
    final on = _fingers.containsValue(right) && !over, col = right ? const Color(0xFF2FBF5B) : const Color(0xFFFF7A3D);
    final q = p + Offset(0, on ? 7 : 0), r = Rect.fromCenter(center: p, width: 92, height: 84);
    if (on) c.drawCircle(p, 66, fill(alpha(Colors.white, .28)));
    rr(c, r.shift(const Offset(0, 9)), 26, shade(col, -.4));
    rr(c, r.shift(q - p), 26, on ? shade(col, .16) : col);
    rr(c, r.deflate(7).shift(q - p), 20, alpha(Colors.white, on ? .34 : .18));
    for (final d in const [-13.0, 11.0]) {
      final s = right ? 1.0 : -1.0;
      c.drawPath(
          Path()
            ..moveTo(q.dx + (d - 7) * s, q.dy - 15)
            ..lineTo(q.dx + (d + 8) * s, q.dy)
            ..lineTo(q.dx + (d - 7) * s, q.dy + 15),
          stroke(Colors.white, 7)..strokeJoin = StrokeJoin.round);
    }
  }
}

class _Dust {
  _Dust(this.x, this.y, this.vx, this.vy, this.life, this.r, this.z);
  double x, y, age = 0;
  final double vx, vy, life, r, z;
}

/// The pickup jumping over a gap, drawn by the game itself.
void _thumb(Canvas c, Size s) => WheelsGame()._still(c, s);

extension on WheelsGame {
  void _still(Canvas c, Size s) {
    size = s;
    // One blue for the whole sky, so that the title can be read on it.
    w = const _World(Color(0xFF1FA2F5), Color(0xFF38B2F8), Color(0xFF45BBF9), Color(0xFF1E8FE0), Color(0xFF9BE84F), Color(0xFF85DB3E), Color(0xFFC98752), Color(0xFFB57544), 'tree');
    ride = Ride.still();
    final b = ride.body;
    final screen = Offset.zero & s;
    _cx = b.x + 1;
    _cy = b.y;
    _clock = 7;
    _s = min(s.width / 4.6, s.height / 5.4);
    _focus = Offset(s.width * .47, s.height * .62);
    _eye = Offset(s.width * .62, _focus.dy - 2.5 * _s);
    _small = .42;
    _ex = _cx - 1 + (_eye.dx - _focus.dx) / _s;
    _ey = _cy + (_eye.dy - _focus.dy) / _s;
    c.save();
    c.clipRect(screen);
    _paintSky(c, screen);
    _paintThings(c, screen);
    _paintGround(c, screen);
    _paintBodies(c, screen);
    c.restore();
  }
}
