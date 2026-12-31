import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/rings.dart';

const ringsDef = GameDef(
  id: 'rings',
  title: 'Ring Escape',
  color: Color(0xFFFF5C93),
  card: Color(0xFFFF5C93),
  ink: Color(0xFFFFFFFF),
  goal: 'Turn the rings and set them all free',
  howTo: [
    'Drag a ring to turn it. When its gap reaches a clip, the clip lets go.',
    'A ring cannot turn while its own clips hold another ring. A clip has the color of its ring.',
    'A knob cannot pass a clip, so try the other way. Closed rings leave once all their clips are open.',
    'Pulling at a stuck ring costs a heart.',
  ],
  create: RingsGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
);

const _steel = Color(0xFF8E99AE);
const _hues = [
  Color(0xFFB45CF6), Color(0xFFFF9A2E), Color(0xFF1FA85B), Color(0xFF4A63F0), Color(0xFFF4515C), //
  Color(0xFFA4D41C), Color(0xFF17B8D8), Color(0xFFFF6FB5), Color(0xFFF2C21B),
];

class RingsGame extends MiniGame {
  late Rings b;
  late List<Color> _col;
  late double _u, _r; // Distance between neighbors, radius of a ring.
  Offset _o = Offset.zero;
  int _lives = 3, _sel = -1, _combo = 0;
  bool _hammer = false, _hammerLeft = true, _refused = false, _dragged = false;
  double _lastAngle = 0, _pull = 0, _bumpAt = -9;
  final _shown = <int, double>{}; // Turn as painted, for turns that the game makes.
  final _outAt = <int, double>{}, _shakeAt = <int, double>{}, _openAt = <Clip2, double>{};

  @override
  Color get bg => const Color(0xFFFFF1E2);
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  @override
  void start() {
    b = Rings.generate(rng, spec.t);
    _col = List.filled(b.list.length, _steel);
    for (var i = 0; i < b.list.length; i++) {
      if (b.list[i].gap == null) continue;
      final used = {
        for (final c in b.clips) ...[if (c.owner == i) _col[c.held], if (c.held == i) _col[c.owner]]
      };
      final free = _hues.where((h) => !used.contains(h)).toList();
      _col[i] = free[rng.nextInt(free.length)];
    }
  }

  @override
  void layout() {
    final xs = b.list.map((r) => r.x), ys = b.list.map((r) => r.y);
    final x0 = xs.reduce(min), x1 = xs.reduce(max), y0 = ys.reduce(min), y1 = ys.reduce(max);
    _u = [(size.width - 20) / (x1 - x0 + .92), (size.height - 16) / (y1 - y0 + .92), 150.0].reduce(min);
    _r = _u * .335;
    _o = mid - Offset((x0 + x1) / 2, (y0 + y1) / 2) * _u;
  }

  Offset _at(int i) => _o + Offset(b.list[i].x, b.list[i].y) * _u;

  @override
  List<Chip2> chips() => [Chip2('Rings left', '${b.left}', color: Pal.aqua)];

  @override
  void onDown(Offset p) {
    _sel = -1;
    var best = _u * .56;
    for (var i = 0; i < b.list.length; i++) {
      final d = (_at(i) - p).distance;
      if (!b.list[i].gone && d < best) {
        best = d;
        _sel = i;
      }
    }
    if (_sel < 0) return;
    if (_hammer) {
      _smash(_sel);
      _sel = -1;
      return;
    }
    _refused = _dragged = false;
    _pull = 0;
    _lastAngle = (p - _at(_sel)).direction;
    sfx(Sfx.tick);
    buzz();
  }

  @override
  void onMove(Offset p) {
    if (_sel < 0) return;
    final d = p - _at(_sel);
    if (d.distance < _r * .3) return;
    final turn = Rings.wrap(d.direction - _lastAngle);
    _lastAngle = d.direction;
    _pull += turn;
    if (_pull.abs() > .12) _dragged = true;
    if (!b.canTurn(_sel)) {
      if (_pull.abs() > .3) _refuse(_sel);
      return;
    }
    _rotate(_sel, turn);
  }

  @override
  void onUp(Offset p) {
    final i = _sel;
    _sel = -1;
    if (i < 0 || _dragged || _refused || b.list[i].gone) return;
    // A tap turns the ring clockwise to its next clip.
    if (!b.canTurn(i)) return _refuse(i);
    _auto(i, 2 * pi);
  }

  void _auto(int i, double d) {
    _shown[i] = b.list[i].turn;
    _rotate(i, d, stop: true);
    sfx(Sfx.slide, volume: .6);
  }

  void _rotate(int i, double d, {bool stop = false}) {
    if (d == 0) return;
    final opened = <Clip2>[], went = b.rotate(i, d, opened, stopAtClip: stop);
    if ((went - d).abs() > .05 && opened.isEmpty && time - _bumpAt > .35) {
      _bumpAt = time;
      _shakeAt[i] = time;
      sfx(Sfx.hit, volume: .5);
      buzz();
    }
    if (opened.isEmpty) return;
    _combo++;
    // A turn that the game makes needs a moment to arrive at the clip.
    final wait = stop ? min(.42, .1 + went.abs() * .1) : 0.0;
    for (final c in opened) _openAt[c] = time + wait;
    after(wait, () {
      sfx(Sfx.merge(_combo));
      sfx(Sfx.pop, volume: .6);
      buzz(1);
      for (final c in opened) {
        fx.burst(_at(c.held) + Offset.fromDirection(c.angle, _r), _col[c.owner], n: 9, speed: 130, size: 4);
      }
      _release();
    });
  }

  void _release() {
    final out = b.release();
    for (final (k, i) in out.indexed) {
      _outAt[i] = time + .08 + k * .1;
      after(.2 + k * .1, () {
        sfx(Sfx.star, volume: .7);
        fx.burst(_at(i), _col[i], n: 16, speed: 230, stars: b.list[i].gap == null);
        fx.ring(_at(i), alpha(_col[i], .8), size: _r * 1.9);
      });
      if (_sel == i) _sel = -1;
    }
    if (out.isEmpty) return;
    if (out.length > 1) fx.say('x${out.length}', _at(out.last), Pal.coral);
    refresh();
    if (b.left == 0) after(.9, () => win(stars: _lives, note: '${b.list.length} rings set free'));
  }

  void _refuse(int i) {
    if (_refused) return;
    _refused = true;
    _shakeAt[i] = time;
    _combo = 0;
    sfx(Sfx.wrong);
    buzz(2);
    // A closed or locked ring shows it plainly, so touching it is free.
    if (b.list[i].gap == null) return host.toast('This ring has no gap. Open its clips first');
    if (b.locked(i)) return host.toast('Free ${b.list[i].lock - b.removed} more rings to unlock it');
    _lives--;
    fx.shake(6);
    refresh();
    if (_lives == 0) after(.6, () => lose('Too many stuck rings'));
  }

  void _smash(int i) {
    _hammer = _hammerLeft = false;
    for (final c in b.clips) {
      if (!c.open && (c.owner == i || c.held == i)) {
        c.open = true;
        _openAt[c] = time;
      }
    }
    fx.shake(12);
    fx.burst(_at(i), _col[i], n: 30, speed: 320);
    sfx(Sfx.shatter);
    buzz(2);
    _release();
    refresh();
  }

  @override
  bool hint() {
    if (_sel >= 0) return false;
    for (var i = 0; i < b.list.length; i++) {
      if (!b.canTurn(i) || b.on(i).isEmpty) continue;
      final d = b.nextTurn(i);
      if (d == null) continue;
      fx.ring(_at(i), Pal.sun, size: _r * 2);
      _auto(i, d + d.sign * .001);
      return true;
    }
    return false;
  }

  @override
  List<Tool> tools() => [
        hintTool(),
        Tool(Icons.gavel_rounded, _hammer ? 'Pick a ring' : 'Hammer', () {
          if (!ready || !_hammerLeft) return;
          _hammer = !_hammer;
          sfx(Sfx.select);
          refresh();
          wake();
        }, badge: _hammerLeft ? '1' : null, enabled: _hammerLeft, active: _hammer, color: _hammer ? Pal.coral : Pal.violet),
      ];

  @override
  void update(double dt) {
    for (final i in _shown.keys.toList()) {
      final to = b.list[i].turn, v = approach(_shown[i]!, to, dt, 13);
      _shown[i] = v;
      if ((v - to).abs() < .004) _shown.remove(i);
    }
  }

  @override
  void paint(Canvas c) {
    final w = _r * .3;
    double grow(int i) => appear(i, step: .025, dur: .5);
    double shake(int i) {
      final t = time - (_shakeAt[i] ?? -9);
      return t > .4 ? 0 : sin(t * 46) * .09 * (1 - t / .4);
    }

    // 0 while the ring is held, up to 1 while it leaves.
    double away(int i) => _outAt[i] == null ? 0 : clamp01((time - _outAt[i]!) / .42);

    for (var i = 0; i < b.list.length; i++) {
      final k = grow(i), a = away(i);
      if (k <= 0 || a >= 1) continue;
      final r = b.list[i], still = b.canTurn(i) || b.locked(i) || r.gap == null;
      at(c, _at(i), k * (1 + .3 * easeOut(a * 1.6)) * (i == _sel ? 1.04 : 1), () {
        final fade = 1 - easeInOut((a - .35) / .65);
        if (r.gap == null) c.drawPath(starPath(Offset.zero, _r * .42), fill(alpha(Pal.sun, fade)));
        if (r.gap == null && fade == 1) c.drawPath(starPath(const Offset(0, -1), _r * .24), fill(const Color(0xFFFFE08A)));
        _tube(c, _r, w, _col[i], r.gap == null ? null : r.gap! + (_shown[i] ?? r.turn) + a * 2,
            knobs: [for (final kn in r.knobs) kn + (_shown[i] ?? r.turn) + a * 2], fade: fade, glow: i == _sel && still);
        if (b.locked(i)) _lock(c, _r * .5, r.lock - b.removed);
      }, angle: shake(i));
    }
    for (final cl in b.clips) {
      final k = min(grow(cl.owner), grow(cl.held));
      if (k < .8) continue;
      final gone = _openAt[cl] == null ? 0.0 : clamp01((time - _openAt[cl]!) / .22);
      if (gone >= 1) continue;
      final bad = time - (_shakeAt[cl.owner] ?? -9) < .5 && !cl.open && b.list[cl.owner].gap != null;
      final to = _at(cl.owner), from = _at(cl.held);
      _arm(c, from, cl.angle, (to - from).distance, _r, w, _col[cl.owner], gone, bad);
    }
    if (_hammer) {
      final a = .35 + .25 * sin(time * 7);
      for (var i = 0; i < b.list.length; i++) {
        if (!b.list[i].gone) c.drawCircle(_at(i), _r * 1.24, stroke(alpha(Pal.coral, a), 3));
      }
      wake(.3);
    }
  }
}

/// A round shiny tube, open at [gap] or closed.
void _tube(Canvas c, double r, double w, Color col, double? gap, {List<double> knobs = const [], double fade = 1, bool glow = false}) {
  if (fade <= 0) return;
  const open = Rings.halfGap;
  void arc(double radius, double width, Color color, [Offset d = Offset.zero]) {
    final p = stroke(alpha(color, fade * color.a), width);
    gap == null
        ? c.drawCircle(d, radius, p)
        : c.drawArc(Rect.fromCircle(center: d, radius: radius), gap + open, 2 * pi - open * 2, false, p);
  }

  arc(r, w * 1.02, const Color(0x2E7A3E1E), Offset(w * .22, w * .34));
  if (glow) arc(r, w * 1.75, alpha(shade(col, .45), .55));
  arc(r, w, Color.lerp(col, Colors.black, .26)!);
  arc(r, w * .8, Color.lerp(col, Colors.black, .06)!, Offset(-w * .03, -w * .05));
  arc(r, w * .52, shade(col, .16), Offset(-w * .06, -w * .1));
  arc(r, w * .2, shade(col, .55), Offset(-w * .09, -w * .16));
  for (final k in knobs) {
    final p = Offset.fromDirection(k, r);
    c.drawCircle(p, w * .86, fill(alpha(Color.lerp(col, Colors.black, .42)!, fade)));
    c.drawCircle(p - Offset(w * .05, w * .08), w * .66, fill(alpha(Color.lerp(col, Colors.black, .1)!, fade)));
    c.drawCircle(p - Offset(w * .22, w * .28), w * .2, fill(alpha(Colors.white, .75 * fade)));
  }
}

/// The arm of the owner, [far] away, with the clip around the tube at the origin.
void _arm(Canvas c, Offset held, double angle, double far, double r, double w, Color col, double gone, bool bad) {
  final dark = Color.lerp(col, Colors.black, .3)!, base = bad ? const Color(0xFFE8202E) : Color.lerp(col, Colors.black, .1)!;
  c.save();
  c.translate(held.dx, held.dy);
  c.rotate(angle);
  final a = 1 - gone, back = gone * w * 1.6;
  Paint body(Rect q, bool along) => Paint()
    ..shader = LinearGradient(
      begin: along ? Alignment.topCenter : Alignment.centerLeft,
      end: along ? Alignment.bottomCenter : Alignment.centerRight,
      colors: [alpha(shade(base, .12), a), alpha(shade(base, .42), a), alpha(base, a), alpha(dark, a)],
      stops: const [0, .3, .6, 1],
    ).createShader(q);
  final rod = Rect.fromLTRB(r + w * .3 + back, -w * .3, far - r - w * .3, w * .3);
  if (rod.width > 0) c.drawRect(rod, body(rod, true));
  // The clip lies over the held tube, a small foot sits on the owner.
  final clip = Rect.fromCenter(center: Offset(r + back, 0), width: w * 1.5, height: w * (1.25 + gone * .8));
  c.drawRRect(RRect.fromRectAndRadius(clip.translate(w * .1, w * .14), Radius.circular(w * .26)), fill(alpha(const Color(0xFF7A3E1E), .2 * a)));
  c.drawRRect(RRect.fromRectAndRadius(clip, Radius.circular(w * .26)), body(clip, true));
  c.drawRRect(RRect.fromRectAndRadius(clip, Radius.circular(w * .26)), stroke(alpha(dark, .55 * a), w * .08));
  final foot = Rect.fromCenter(center: Offset(far - r, 0), width: w * 1.04, height: w * .8);
  c.drawRRect(RRect.fromRectAndRadius(foot, Radius.circular(w * .22)), body(foot, true));
  c.restore();
  if (bad) {
    final p = held + Offset.fromDirection(angle, r);
    c.drawCircle(p, w * 1.05, fill(const Color(0xFFE8202E)));
    cross(c, p, w * .4, Colors.white, w * .28);
  }
}

void _lock(Canvas c, double s, int n) {
  c.drawArc(Rect.fromCenter(center: Offset(0, -s * .34), width: s * .82, height: s * .95), pi, pi, false, stroke(const Color(0xFF6B7488), s * .2));
  final r = Rect.fromCenter(center: Offset(0, s * .22), width: s * 1.32, height: s * 1.08);
  rr(c, r, s * .26, const Color(0xFF39415A));
  rr(c, Rect.fromLTRB(r.left, r.top, r.right, r.bottom - s * .12), s * .26, const Color(0xFF515B7A));
  text(c, '$n', Offset(0, s * .18), s * .78, Colors.white);
}

/// The board itself, close up.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * 1.15), u = k * .54, r = u * .36, w = r * .34;
  c.translate(s.width / 2, s.height * .6);
  c.rotate(-.1);
  final more = (s.width / 2 / u).ceil() + 1;
  Offset at(num x, num y) => Offset(x * u, y * u);
  const cols = [Color(0xFF3D5BF5), Color(0xFFFFC61A), Color(0xFF14B86A), Color(0xFFFF8A1F), Color(0xFF9B4DFF)];
  final rings = <(Offset, Color, double?)>[
    (at(-.42, -.3), cols[1], -2.2), (at(artSplit ? .63 : .58, -.34), Colors.white, null), (at(.1, artSplit ? .43 : .56), cols[0], .5), (at(-.9, .56), cols[2], 2.2), //
    for (var i = 1; i < more; i++) ...[
      (at(.1 + i, .56), cols[(i + 2) % 5], -1.1 + i), (at(.58 + i, -.34), cols[(i + 3) % 5], i + 1.0),
      (at(-.42 - i, -.3), cols[(i + 3) % 5], i * 1.0), (at(-.9 - i, .56), cols[(i + 1) % 5], 2.9 - i),
    ],
  ];
  for (final (i, (p, col, gap)) in rings.indexed) {
    if (artSplit && (i == 1 || i == 2) != artFront) continue;
    c.save();
    c.translate(p.dx, p.dy);
    if (gap == null) c.drawPath(starPath(Offset.zero, r * .5), fill(const Color(0xFFFFD23C)));
    _tube(c, r, w, col == Colors.white ? const Color(0xFFD5DCEC) : col, gap);
    c.restore();
  }
  void arm(int held, int owner) {
    final d = rings[owner].$1 - rings[held].$1, col = rings[owner].$2;
    _arm(c, rings[held].$1, d.direction, d.distance, r, w, col == Colors.white ? const Color(0xFFB4BFD6) : col, 0, false);
  }

  if (artBack) arm(0, 1);
  if (artFront) arm(2, 1);
  if (artBack) arm(3, 2);
}
