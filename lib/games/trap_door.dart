import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/traps.dart';

const trapsDef = GameDef(
  id: 'traps',
  title: 'Trap Door',
  color: Color(0xFF7A5CFF),
  card: Color(0xFF7A5CFF),
  ink: Color(0xFFFFFFFF),
  goal: 'Reach the door. Trust nothing!',
  howTo: [
    'Move with the arrows and jump with the big button. A short touch makes a low jump.',
    'The floor, the ceiling and even the door can trick you.',
    'You start again at once and as often as you like. Remember where the traps are!',
    'Fewer falls earn more stars. A hint shows a safe way, a second one plays it for you.',
  ],
  create: TrapsGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
);

/// Colors of a level: the rooms, the walls and the traps.
class _Look {
  const _Look(this.room, this.wall, this.trap);
  final Color room, wall, trap;
}

const _looks = [
  _Look(Color(0xFF8D78FF), Color(0xFF2A1C66), Color(0xFFFFFFFF)),
  _Look(Color(0xFF2CC6B4), Color(0xFF0C3B47), Color(0xFFFFFFFF)),
  _Look(Color(0xFFFF8576), Color(0xFF571B3C), Color(0xFFFFFFFF)),
  _Look(Color(0xFF55B4FF), Color(0xFF10305F), Color(0xFFFFFFFF)),
  _Look(Color(0xFF94CF52), Color(0xFF1B4530), Color(0xFFFFFFFF)),
  _Look(Color(0xFFFF8CC6), Color(0xFF511A54), Color(0xFFFFFFFF)),
];

const _words = ['Oops!', 'Gotcha!', 'Surprise!', 'Too trusting!', 'Nope!', 'So close!', 'Again!', 'Hehe!', 'Watch out!', 'Ouch!'];

class TrapsGame extends MiniGame {
  late TrapWorld _first, w;
  late List<int> _keys;
  late _Look _look;
  int _deaths = 0, _word = 0, _demo = -1;
  double _rest = 0, _x0 = 0, _y0 = 0, _squash = 0, _run = 0, _face = 1, _blink = 0;
  double _deadAt = -9, _bornAt = 0;
  bool _guide = false;
  final _marks = <Offset>[], _path = <Offset>[], _scarf = <Offset>[];
  final _fingers = <int, int>{}; // -1 left, 1 right, 2 jump.

  double _s = 20;
  Offset _o = Offset.zero;
  static const _pad = 116.0;

  @override
  Color get bg => _look.wall;
  @override
  bool get realtime => true;
  @override
  bool get fullScreen => true;
  @override
  bool get multiTouch => true;
  @override
  double get introLength => .3;

  @override
  void start() {
    _look = _looks[(spec.level - 1) ~/ 3 % _looks.length];
    final (world, keys) = TrapWorld.generate(rng, spec.t, spec.level);
    _first = world;
    _keys = keys;
    w = _first.copy();
    _x0 = w.x;
    _y0 = w.y;
    _word = rng.nextInt(_words.length);
  }

  @override
  void layout() {
    final n = _first.floors * TrapWorld.h;
    _s = min(size.width / TrapWorld.w, (size.height - _pad) / n);
    _o = Offset((size.width - _s * TrapWorld.w) / 2, max(0, (size.height - _pad - _s * n) * .5));
    _scarf.clear();
  }

  @override
  List<Chip2> chips() => [Chip2('Falls', '$_deaths', color: Pal.aqua)];

  // ---- Buttons ----

  double get _by => size.height - _pad * .46;
  double get _bw => min(size.width, 520);
  Offset get _left => Offset(size.width / 2 - _bw / 2 + 50, _by);
  Offset get _right => _left + const Offset(82, 0);
  Offset get _jump => Offset(size.width / 2 + _bw / 2 - 56, _by);
  Offset get _bulb => Offset((_right.dx + _jump.dx) / 2 + 2, _by + 4);

  @override
  void onFinger(int id, Offset? p) {
    if (p == null) {
      _fingers.remove(id);
      return;
    }
    if (over) return;
    if (!_fingers.containsKey(id) && (p - _bulb).distance < 30) return useHint();
    final side = p.dx > _bulb.dx ? 2 : (p.dx < (_left.dx + _right.dx) / 2 ? -1 : 1);
    if (_fingers[id] == side) return;
    // A finger may slide between the arrows, but not over to the jump.
    if (_fingers.containsKey(id) && (side == 2) != (_fingers[id] == 2)) return;
    _fingers[id] = side;
    if (_demo >= 0) _demo = -1;
    buzz();
  }

  int get _dir => (_fingers.containsValue(1) ? 1 : 0) - (_fingers.containsValue(-1) ? 1 : 0);

  // ---- Running ----

  Offset _px(double x, double y) => _o + Offset(x, y) * _s;

  void _again() {
    w = _first.copy();
    _x0 = w.x;
    _y0 = w.y;
    _face = 1;
    _bornAt = time;
    _scarf.clear();
  }

  @override
  void update(double dt) {
    if (time < introLength) return;
    if (w.dead) {
      if (time - _deadAt > .62) {
        _again();
        sfx(Sfx.tap, volume: .5);
      }
      return;
    }
    if (over || w.won) return;
    _rest += dt;
    while (_rest >= TrapWorld.dt && !w.dead && !w.won) {
      _rest -= TrapWorld.dt;
      _x0 = w.x;
      _y0 = w.y;
      final from = w.floor;
      if (_demo >= 0 && _demo < _keys.length) {
        final k = _keys[_demo++];
        w.step(k ~/ 2 - 1, k.isOdd);
      } else {
        w.step(_dir, _fingers.containsValue(2));
      }
      if (w.floor != from && w.swapped) fx.say('Left is right!', _px(TrapWorld.w / 2, w.floor * TrapWorld.h + 1.6), Colors.white, size: 22);
      w.events.forEach(_event);
      w.events.clear();
    }
    if (w.vx.abs() > .5) _face = w.vx.sign;
    _run += w.vx.abs() * dt;
    _squash = approach(_squash, 0, dt, 11);
    _blink = (time * .37) % 1 < .035 ? 1 : 0;
    _wave(dt);
  }

  void _event(String e) {
    switch (e) {
      case 'jump':
        _squash = -.24;
        sfx(Sfx.pop, volume: .5);
      case 'land':
        _squash = .26;
        sfx(Sfx.tick, volume: .6);
        fx.burst(_px(w.x, w.y), shade(_look.room, .35), n: 5, speed: 60, size: 3);
      case 'bonk':
        sfx(Sfx.hit, volume: .6);
      case 'slam':
        sfx(Sfx.boom);
        fx.shake(9);
        buzz(2);
      case 'snap' || 'crumble':
        sfx(Sfx.place);
        fx.shake(4);
      case 'pop' || 'slide' || 'grow':
        sfx(Sfx.flip);
      case 'drop' || 'dart' || 'chase' || 'door':
        sfx(Sfx.whoosh);
      case 'ball':
        sfx(Sfx.slide);
      case 'spring':
        sfx(Sfx.bounce);
        _squash = -.4;
      case 'coin':
        sfx(Sfx.coin);
        after(.06, () {
          sfx(Sfx.boom);
          fx.shake(9);
        });
      case 'dead':
        _dead();
      case 'won':
        sfx(Sfx.goal);
        _guide = false;
        final stars = _demo >= 0 ? 1 : (_deaths < 3 ? 3 : (_deaths < 8 ? 2 : 1));
        after(.3, () => win(stars: stars, note: _deaths == 0 ? 'Not a single fall!' : '$_deaths ${_deaths == 1 ? 'fall' : 'falls'} on the way'));
    }
  }

  void _dead() {
    _deaths++;
    _demo = -1;
    _deadAt = time;
    final p = _px(w.x, w.y - TrapWorld.ph / 2);
    _marks.add(Offset(w.x, min(w.y, TrapWorld.base(w.floor) + .5) - TrapWorld.ph / 2));
    if (_marks.length > 12) _marks.removeAt(0);
    fx.burst(p, Colors.white, n: 16, speed: 230);
    fx.burst(p, Pal.red, n: 8, speed: 170, size: 4);
    fx.shake(10);
    if (_deaths % 2 == 1) fx.say(_words[_word++ % _words.length], Offset(p.dx.clamp(80, size.width - 80), p.dy - 20), Colors.white, size: 24);
    sfx(Sfx.shatter);
    buzz(2);
    refresh();
  }

  @override
  bool hint() {
    if (_demo >= 0 || w.won) return false;
    if (!_guide) {
      _guide = true;
      _path.clear();
      final g = _first.copy();
      for (final (i, k) in _keys.indexed) {
        if (i % 5 == 0) _path.add(Offset(g.x, g.y - TrapWorld.ph / 2));
        g.step(k ~/ 2 - 1, k.isOdd);
      }
      host.toast('A safe way. One more hint plays it');
      return true;
    }
    _again();
    _rest = 0;
    _demo = 0;
    return true;
  }

  /// The scarf follows the neck like a short rope.
  void _wave(double dt) {
    final neck = _neck;
    if (_scarf.isEmpty) {
      for (var i = 0; i < 5; i++) _scarf.add(neck - Offset(_face * i * _s * .12, 0));
    }
    _scarf[0] = neck;
    for (var i = 1; i < _scarf.length; i++) {
      var p = _scarf[i] + Offset(-_face * _s * 1.1 * dt, (_s * 1.6 + sin(time * 13 + i * 1.3) * _s * 1.8) * dt);
      final d = p - _scarf[i - 1], l = _s * .15;
      if (d.distance > l) p = _scarf[i - 1] + d / d.distance * l;
      _scarf[i] = p;
    }
  }

  Offset get _feet {
    final k = clamp01(_rest / TrapWorld.dt);
    return _px(_x0 + (w.x - _x0) * k, _y0 + (w.y - _y0) * k);
  }

  Offset get _neck => _feet - Offset(_face * _s * .12, _s * .3);

  // ---- Painting ----

  @override
  void paintWorld(Canvas c, Rect screen) {
    c.drawRect(screen, fill(_look.wall));
    _bricks(c, screen);
    if (size.isEmpty) return;
    c.save();
    c.translate(_o.dx, _o.dy);
    c.scale(_s);
    paintRooms(c, w, _look, time);
    c.restore();
    if (_guide) {
      for (final (i, p) in _path.indexed) {
        final glow = .5 + .5 * sin(i * .35 - time * 6);
        c.drawCircle(_px(p.dx, p.dy), _s * (.07 + .05 * glow), fill(alpha(Colors.white, .45 + .5 * glow)));
      }
    }
    for (final (i, m) in _marks.indexed) {
      cross(c, _px(m.dx, m.dy), _s * .11, alpha(_look.wall, .25 + .3 * (i + 1) / _marks.length), _s * .08);
    }
    _player(c);
  }

  void _bricks(Canvas c, Rect r) {
    final p = stroke(alpha(Colors.white, .035), 5);
    for (var y = r.top + 18, k = 0; y < r.bottom; y += 34, k++) {
      for (var x = r.left + (k.isEven ? 10 : 48); x < r.right; x += 76) {
        if ((x * 7 + y * 13).round() % 3 == 0) continue;
        c.drawLine(Offset(x, y), Offset(x + 24, y), p);
      }
    }
  }

  void _player(Canvas c) {
    if (w.dead) return;
    final born = backOut((time - _bornAt - .02) / .25), won = w.won ? clamp01((time - _wonAt) / .3) : 0.0;
    if (born <= 0 || won >= 1) return;
    if (_scarf.length > 1) {
      for (var i = 1; i < _scarf.length; i++) {
        c.drawLine(_scarf[i - 1], _scarf[i], stroke(alpha(const Color(0xFFFF3B52), 1 - won), _s * (.17 - i * .012)));
      }
    }
    at(c, _feet, _s * born * (1 - won), () => hero(c, face: _face, run: w.ground ? _run : -1, moving: w.vx.abs() > .6, squash: _squash, vy: w.vy, blink: _blink > 0));
  }

  double _wonAtValue = -1;
  double get _wonAt {
    if (_wonAtValue < 0) _wonAtValue = time;
    return _wonAtValue;
  }

  @override
  void paint(Canvas c) {
    void button(Offset p, double r, bool down, void Function(Color ink) icon) {
      final k = down ? .92 : 1.0;
      at(c, p, k * appear(2), () {
        c.drawCircle(const Offset(0, 4), r, fill(const Color(0x40000000)));
        c.drawCircle(Offset.zero, r, fill(alpha(Colors.white, down ? .95 : .2)));
        c.drawCircle(Offset.zero, r - 1.5, stroke(alpha(Colors.white, .85), 3));
        icon(down ? _look.wall : Colors.white);
      });
    }

    Path arrow(double r) => polygon([Offset(r * .95, 0), Offset(-r * .55, -r * .85), Offset(-r * .55, r * .85)]);
    void head(double turn, Color ink) => at(c, Offset.zero, 1, () {
          c.drawPath(arrow(12), fill(ink));
          c.drawPath(arrow(12), stroke(ink, 5));
        }, angle: turn);
    button(_left, 36, _fingers.containsValue(-1), (i) => head(pi, i));
    button(_right, 36, _fingers.containsValue(1), (i) => head(0, i));
    button(_jump, 44, _fingers.containsValue(2), (i) => head(-pi / 2, i));
    at(c, _bulb, appear(3), () {
      c.drawCircle(Offset.zero, 24, fill(Pal.sun));
      _icon(c, Icons.lightbulb_rounded, 27, Colors.white);
      c.drawCircle(const Offset(19, -18), 10.5, fill(Colors.white));
      text(c, '${host.hints}', const Offset(19, -18), 12.5, _look.wall);
    });
  }
}

void _icon(Canvas c, IconData i, double size, Color col) {
  final t = TextPainter(
      text: TextSpan(text: String.fromCharCode(i.codePoint), style: TextStyle(fontFamily: i.fontFamily, package: i.fontPackage, fontSize: size, color: col)),
      textDirection: TextDirection.ltr)
    ..layout();
  t.paint(c, Offset(-t.width / 2, -t.height / 2));
  t.dispose();
}

/// The little runner. One unit is one tile; the origin is between his feet.
void hero(Canvas c, {double face = 1, double run = -1, bool moving = false, double squash = 0, double vy = 0, bool blink = false}) {
  const ink = Color(0xFF241A3D);
  c.save();
  c.scale(face * (1 + squash * .7), 1 - squash);
  final swing = run >= 0 && moving ? sin(run * 5.2) : 0.0, air = run < 0;
  for (final k in [-1.0, 1.0]) {
    final x = k * .13 + swing * k * .13, y = air ? -.02 : -max(0.0, swing * k) * .1;
    c.drawLine(Offset(k * .13, -.2), Offset(x, y - .05), stroke(ink, .11));
  }
  final body = RRect.fromRectAndCorners(const Rect.fromLTRB(-.29, -.82, .29, -.14),
      topLeft: const Radius.circular(.27), topRight: const Radius.circular(.27), bottomLeft: const Radius.circular(.14), bottomRight: const Radius.circular(.14));
  c.drawRRect(body, fill(Colors.white));
  c.save();
  c.clipRRect(body);
  c.drawRect(const Rect.fromLTRB(-.3, -.9, -.17, 0), fill(const Color(0x1F241A3D)));
  c.drawRect(const Rect.fromLTRB(-.3, -.37, .3, -.24), fill(const Color(0xFFFF3B52)));
  c.restore();
  // Big eyes look where he goes, and get bigger in a fall.
  final up = (vy / 40).clamp(-.05, .06), h = blink ? .03 : (vy > 9 ? .125 : .1);
  for (final x in [.03, .2]) {
    c.drawOval(Rect.fromCenter(center: Offset(x, -.56 + up), width: .095, height: h * 2), fill(ink));
    if (!blink) c.drawCircle(Offset(x + .018, -.6 + up), .022, fill(Colors.white));
  }
  c.restore();
}

/// All floors of [w] in tiles, from the top left corner.
void paintRooms(Canvas c, TrapWorld w, _Look k, double time) {
  const h = TrapWorld.h, room = h - TrapWorld.slab;
  final deep = Color.lerp(k.room, k.wall, .45)!;
  Rect rect(Box b) => Rect.fromLTRB(b.l, b.t, b.r, b.b);
  Rect box(int f, double a, double b, double top, double bottom) => rect(TrapWorld.box(f, a, b, top, bottom));

  void spikes(int f, double a, double b, double y, double height, {bool down = false, Color? color}) {
    final r = box(f, a, b, y, y), n = max(1, (r.width / .3).round()), s = r.width / n;
    final p = Path();
    for (var i = 0; i < n; i++) {
      p
        ..moveTo(r.left + s * i + .015, r.top)
        ..lineTo(r.left + s * (i + .5), r.top + (down ? height : -height))
        ..lineTo(r.left + s * (i + 1) - .015, r.top)
        ..close();
    }
    c.drawPath(p, fill(color ?? k.trap));
  }

  for (var f = 0; f < w.floors; f++) {
    final g = TrapWorld.base(f), here = Rect.fromLTRB(0, g - room, TrapWorld.w, g);
    final swap = w.traps.any((t) => t.kind == Trap.swap && t.floor == f);
    final tone = swap ? Color.lerp(k.room, const Color(0xFFFFE14D), .35)! : k.room;
    c.drawRect(here.inflate(.01), Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(tone, k.wall, .2)!, tone, tone], stops: const [0, .45, 1]).createShader(here));
    if (f < w.floors - 1) c.drawRect(box(f, TrapWorld.shaft, TrapWorld.w, .01, -TrapWorld.slab - .01), fill(Color.lerp(tone, k.wall, .1)!));
    // Which way to go, painted on the wall.
    final d = f.isEven ? 1.0 : -1.0;
    for (var i = 0; i < 3; i++) {
      final x = TrapWorld.flip(f, .75 + i * .42), y = g - room * .62;
      c.drawPath(
          Path()
            ..moveTo(x - d * .11, y - .22)
            ..lineTo(x + d * .11, y)
            ..lineTo(x - d * .11, y + .22),
          stroke(alpha(k.wall, .14 + .16 * max(0, sin(time * 4 - i * .9))), .12));
    }
    if (swap) {
      for (final s in [1.0, -1.0]) {
        final y = g - room * .62 + s * .2, x = TrapWorld.w / 2;
        c.drawLine(Offset(x - .5, y), Offset(x + .5, y), stroke(alpha(k.wall, .4), .12));
        c.drawPath(polygon([Offset(x + s * .85, y), Offset(x + s * .45, y - .22), Offset(x + s * .45, y + .22)]), fill(alpha(k.wall, .4)));
      }
    }
    // Pits, with the pieces of the floor that just broke away.
    for (final (a, b) in w.holes(f)) {
      if (a >= TrapWorld.shaft && f < w.floors - 1) continue;
      final r = box(f, max(0, a), b, .01, -TrapWorld.slab + .16);
      c.drawRect(r, fill(deep));
      spikes(f, max(0, a), b, -TrapWorld.slab + .15, .42);
    }
  }

  // The door.
  {
    final f = w.floors - 1, x = TrapWorld.flip(f, w.doorU), y = TrapWorld.base(f) - w.doorUp;
    c.save();
    c.translate(x, y);
    final frame = RRect.fromRectAndCorners(const Rect.fromLTRB(-.48, -1.42, .48, 0), topLeft: const Radius.circular(.46), topRight: const Radius.circular(.46));
    c.drawCircle(const Offset(0, -.7), .95 + .06 * sin(time * 3), fill(alpha(const Color(0xFFFFF2B0), .22)));
    c.drawRRect(frame, fill(k.wall));
    c.drawRRect(frame.deflate(.11), fill(const Color(0xFFFFD23C)));
    c.drawRRect(RRect.fromRectAndCorners(const Rect.fromLTRB(-.2, -1.18, .37, 0), topRight: const Radius.circular(.33)), fill(const Color(0xFFFFF0A8)));
    c.drawCircle(const Offset(-.26, -.62), .06, fill(k.wall));
    if (w.doorUp > 0) {
      for (final s in [-1.0, 1.0]) c.drawLine(Offset(s * .25, .02), Offset(s * .25, .16 + .1 * sin(time * 30)), stroke(k.wall, .1));
    }
    c.restore();
  }

  for (final t in w.traps) {
    final f = t.floor, g = TrapWorld.base(f);
    switch (t.kind) {
      case Trap.snap || Trap.crumble:
        if (t.kind == Trap.crumble && t.on && t.t < t.c && t.t > t.c - .6) {
          // Cracks give it away just in time.
          final r = box(f, 0, t.b, 0, -.4);
          for (var i = 0; i < 4; i++) {
            final x = r.left + r.width * (i + .6) / 4.4;
            c.drawPath(Path()..addPolygon([Offset(x, g), Offset(x + .1, g + .18), Offset(x - .05, g + .32)], false), stroke(alpha(k.room, .7), .05));
          }
        }
        final fell = t.kind == Trap.snap ? t.t : t.t - t.c;
        if (fell < 0 || fell > .4) break;
        final r = box(f, max(0, t.a), t.b, 0, -.5), n = max(2, r.width.round());
        c.save();
        c.clipRect(Rect.fromLTRB(r.left, g - 1, r.right, g + TrapWorld.slab - .15));
        for (var i = 0; i < n; i++) {
          final q = Rect.fromLTWH(r.left + r.width / n * i, 0, r.width / n - .04, .5), o = Offset(q.center.dx, g + .25 + 22 * fell * fell + i % 2 * fell);
          at(c, o, 1, () => c.drawRect(Rect.fromCenter(center: Offset.zero, width: q.width, height: .5), fill(k.wall)), angle: fell * (i.isEven ? 1.6 : -1.3));
        }
        c.restore();
      case Trap.pop:
        if (t.on) spikes(f, t.a, t.b, 0, .62 * backOut(t.t / .09));
      case Trap.slide:
        final s = t.t <= 0 ? 0 : t.c * min(1, t.t / .28);
        spikes(f, t.a + s, t.b + s, 0, .62);
      case Trap.drop:
        final y = TrapWorld.dropBottom(t);
        if (!t.on) {
          // Only a thin seam in the ceiling.
          final r = box(f, t.a, t.b, room, room);
          for (final x in [r.left, r.right]) c.drawLine(Offset(x, r.top - .3), Offset(x, r.top), stroke(alpha(k.room, .3), .04));
          break;
        }
        final r = box(f, t.a, t.b, y + 1, y);
        rr(c, r, .1, k.wall);
        rr(c, r.deflate(.13), .06, Color.lerp(k.wall, k.room, .22)!);
        final e = Offset(r.center.dx, r.center.dy);
        for (final s in [-1.0, 1.0]) {
          c.drawLine(e + Offset(s * .34, -.22), e + Offset(s * .12, -.08), stroke(k.trap, .08));
          c.drawCircle(e + Offset(s * .22, .06), .08, fill(k.trap));
        }
      case Trap.ball:
        final x = TrapWorld.flip(f, TrapWorld.ballAt(t));
        if (!t.on || TrapWorld.ballAt(t) < t.b) break;
        at(c, Offset(x, g - .4), backOut(t.t / .15), () {
          for (var i = 0; i < 8; i++) {
            c.rotate(pi / 4);
            c.drawPath(polygon([const Offset(-.13, -.28), const Offset(0, -.46), const Offset(.13, -.28)]), fill(k.trap));
          }
          c.drawCircle(Offset.zero, .33, fill(k.wall));
          c.drawCircle(const Offset(-.1, -.1), .08, fill(alpha(k.trap, .7)));
        }, angle: (f.isEven ? -1 : 1) * t.t * 13);
      case Trap.hidden:
        if (!t.on) break;
        final r = box(f, t.a, t.b, t.c + .8, t.c).translate(0, -.1 * max(0, 1 - t.t * 6));
        rr(c, r, .1, k.wall);
        text(c, '?', r.center, .6, k.trap);
      case Trap.spring:
        final r = box(f, t.a, t.b, .16 + (t.on ? .5 * max(0, 1 - t.t * 3) : 0), 0);
        rr(c, r, .08, const Color(0xFFFF3B52));
        c.drawRect(Rect.fromLTRB(r.left + .1, r.top + .13, r.right - .1, g), fill(k.wall));
        spikes(f, t.a - .7, t.b + .7, room, .5, down: true);
      case Trap.coin:
        final p = Offset(TrapWorld.flip(f, t.a), g - t.c);
        if (!t.on) {
          at(c, p, .3, () => c.drawCircle(Offset.zero, 1, fill(const Color(0xFFFFC61A))), scaleY: .3);
          c.save();
          c.translate(p.dx, p.dy + .04 * sin(time * 4));
          c.scale(max(.15, cos(time * 3).abs()), 1);
          c.drawCircle(Offset.zero, .3, fill(const Color(0xFFE09A00)));
          c.drawCircle(Offset.zero, .22, fill(const Color(0xFFFFE27A)));
          c.restore();
        } else if (t.t < .34) {
          final e = easeOut(t.t / .3);
          c.drawCircle(p, 1.15 * e, fill(alpha(const Color(0xFFFF7A1A), 1 - t.t / .4)));
          c.drawCircle(p, .75 * e, fill(alpha(const Color(0xFFFFE27A), 1 - t.t / .4)));
        }
      case Trap.crusher:
        final y = room * (1 - TrapWorld.press(t, w.time)), r = box(f, t.a, t.b, room + .02, y + .3);
        c.drawRect(r, fill(k.wall));
        c.drawRect(Rect.fromLTRB(r.left + .14, r.bottom - .26, r.right - .14, r.bottom - .16), fill(k.trap.withValues(alpha: .25)));
        spikes(f, t.a, t.b, y + .31, .31, down: true);
      case Trap.dart:
        final u = t.a - 12 * t.t, wall = Offset(TrapWorld.flip(f, 11.86), g - t.d);
        c.drawCircle(wall, .13, fill(k.wall));
        if (!t.on || u < t.b) break;
        final d = f.isEven ? -1.0 : 1.0, p = Offset(TrapWorld.flip(f, u), g - t.d);
        c.drawLine(p - Offset(d * .5, 0), p + Offset(d * .2, 0), stroke(k.wall, .1));
        c.drawPath(polygon([p + Offset(d * .5, 0), p + Offset(d * .12, -.17), p + Offset(d * .12, .17)]), fill(k.trap));
        for (final s in [-1.0, 1.0]) c.drawLine(p - Offset(d * .5, 0), p - Offset(d * .66, s * .13), stroke(const Color(0xFFFF3B52), .08));
      case Trap.plate:
        final y = TrapWorld.platDrop(t);
        if (y > .7) break;
        final shake = t.on && t.t < .28 ? .03 * sin(t.t * 90) : 0.0;
        rr(c, box(f, t.a, t.b, -y, -.3 - y).translate(shake, 0), .08, k.wall);
      case Trap.chase:
        if (!t.on) break;
        final u = w.chaseAt(t);
        if (u >= 9.4) break;
        final d = f.isEven ? 1.0 : -1.0, x = TrapWorld.flip(f, max(0, u - .4)), r = Rect.fromLTRB(min(TrapWorld.flip(f, 0), x), g - room, max(TrapWorld.flip(f, 0), x), g);
        c.drawRect(r, fill(k.wall));
        if (u <= .4) break;
        final p = Path();
        const n = 10, s = room / n;
        for (var i = 0; i < n; i++) {
          p
            ..moveTo(x, g - room + s * i)
            ..lineTo(x + d * .42, g - room + s * (i + .5))
            ..lineTo(x, g - room + s * (i + 1))
            ..close();
        }
        c.drawPath(p, fill(k.trap));
      case Trap.pit || Trap.grow || Trap.swap:
        break;
    }
  }
}

/// A room close up: he jumps, and the floor is not to be trusted.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * 1.15), u = k * .235, wide = s.width / 2 / u + 2;
  const look = _Look(Color(0xFF7A5CFF), Color(0xFF24144F), Color(0xFFFFFFFF));
  c.translate(s.width / 2 - u * .1, s.height * .5 + u * 1.05);
  c.rotate(-.06);
  c.scale(u);
  if (artBack) _thumbScene(c, look, wide);
  if (!artFront) return;
  // The runner in the middle of his jump.
  c.save();
  c.translate(artSplit ? -.52 : -.5, -.62);
  c.rotate(-.12);
  c.scale(artSplit ? 1.7 : 1.5);
  final scarf = Path()
    ..moveTo(-.2, -.31)
    ..quadraticBezierTo(-.45, -.5, -.62, -.3)
    ..quadraticBezierTo(-.75, -.16, -.92, -.32);
  c.drawPath(scarf, stroke(const Color(0xFFFF3B52), .14));
  hero(c, vy: 12);
  c.restore();
}

void _thumbScene(Canvas c, _Look look, double wide) {
  // The floor with a pit in it.
  final floor = Path()
    ..addRect(Rect.fromLTRB(-wide, 0, -.95, 6))
    ..addRect(Rect.fromLTRB(.75, 0, wide, 6))
    ..addRect(const Rect.fromLTRB(-1, 1.05, .8, 6));
  c.drawPath(floor, fill(look.wall));
  final teeth = Path();
  for (var i = 0; i < 4; i++) {
    final x = -.95 + i * .425;
    teeth.addPolygon([Offset(x + .02, 1.06), Offset(x + .21, .4), Offset(x + .4, 1.06)], true);
  }
  for (var i = 0; i < 3; i++) {
    final x = -wide.ceilToDouble() + 1 + i * .4;
    if (x < -2.6) teeth.addPolygon([Offset(x, 0), Offset(x + .19, -.6), Offset(x + .38, 0)], true);
  }
  c.drawPath(teeth, fill(Colors.white));
  // Pieces of the floor are still falling.
  for (final (p, a) in const [(Offset(-.55, .22), .5), (Offset(.36, .3), -.4)]) {
    at(c, p, 1, () => c.drawRect(Rect.fromCenter(center: Offset.zero, width: .52, height: .34), fill(look.wall)), angle: a);
  }
  // The door.
  c.save();
  c.translate(1.42, 0);
  c.scale(1.12);
  c.drawCircle(const Offset(0, -.7), 1.02, fill(const Color(0x38FFF2B0)));
  final frame = RRect.fromRectAndCorners(const Rect.fromLTRB(-.48, -1.42, .48, 0), topLeft: const Radius.circular(.46), topRight: const Radius.circular(.46));
  c.drawRRect(frame, fill(look.wall));
  c.drawRRect(frame.deflate(.11), fill(const Color(0xFFFFD23C)));
  c.drawRRect(RRect.fromRectAndCorners(const Rect.fromLTRB(-.2, -1.18, .37, 0), topRight: const Radius.circular(.33)), fill(const Color(0xFFFFF0A8)));
  c.drawCircle(const Offset(-.26, -.62), .06, fill(look.wall));
  c.restore();
}
