import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const towerDef = GameDef(
  id: 'tower',
  title: 'Bouncy Tower',
  shelf: Shelf.arcade,
  color: Color(0xFFD6457F),
  goal: 'Drop through the gaps to the bottom',
  howTo: [
    'Drag left or right to turn the tower.',
    'Let the ball fall through the gaps. Dark red parts cost a heart.',
    'Fall through three floors in a row and the ball turns into a fireball that smashes the next floor.',
  ],
  create: TowerGame.new,
  thumb: _thumb,
);

const _sect = 16; // sectors per floor

class _Floor {
  _Floor(this.kind);
  final List<int> kind; // 0 gap, 1 safe, 2 danger
  double brokenAt = -1;
  double spin = 0;
}

class _Splat {
  _Splat(this.floor, this.angle, this.at);
  final int floor;
  final double angle, at;
}

class TowerGame extends MiniGame {
  final floors = <_Floor>[];
  final _splats = <_Splat>[];
  double rot = 0, _rotV = 0, y = -.6, vy = 0, cam = -.6;
  late double R, unit;
  int _next = 0, _combo = 0;
  late int _lives, _maxL;
  Offset? _last;
  double _squash = 0, _hurtAt = -9;
  final _trail = <double>[];
  late Color _a, _b;

  @override
  Color get bg => const Color(0xFF3C1D4F);
  @override
  bool get realtime => true;
  @override
  int get lives => _lives;
  @override
  int get maxLives => _maxL;

  @override
  void start() {
    final n = spec.lerpInt(9, 32);
    _lives = _maxL = 3 - spec.diff.index ~/ 2;
    final hue = rng.nextInt(4);
    _a = const [Color(0xFFFFD9A8), Color(0xFFA8F0E0), Color(0xFFBFD4FF), Color(0xFFFFC2DE)][hue];
    _b = const [Color(0xFFFFB86B), Color(0xFF55D6BE), Color(0xFF7FA8FF), Color(0xFFFF8EC0)][hue];
    var gapAt = 2;
    for (var i = 0; i < n; i++) {
      final k = List.filled(_sect, 1);
      final gap = max(2, 5 - (spec.t * 2.4).round() - (i % 5 == 4 ? 1 : 0));
      if (i > 0) gapAt = (gapAt + 2 + rng.nextInt(_sect - 4)) % _sect;
      if (i > 0) {
        final danger = (spec.t * 6 + i / n * 2.5 + rng.nextDouble() * 1.5).floor();
        for (var d = 0, tries = 0; d < danger && tries < 40; tries++) {
          final s = (gapAt + gap + rng.nextInt(_sect - gap)) % _sect;
          // The spot straight under the last gap stays safe on gentle levels.
          if (k[s] != 1) continue;
          k[s] = 2;
          d++;
        }
      }
      for (var g = 0; g < gap; g++) k[(gapAt + g) % _sect] = 0;
      if (rng.nextDouble() < .25 && gap > 2) k[(gapAt + 8) % _sect] = 0;
      floors.add(_Floor(k)..spin = spec.t > .62 && i > 3 && i % 4 == 2 ? (rng.nextBool() ? .5 : -.5) * spec.t : 0);
    }
    floors.add(_Floor(List.filled(_sect, 1)));
    // Start above solid ground.
    rot = 0;
    for (var s = 0; s < _sect; s++) {
      if (_kindAt(0) == 1 && _kindAt(0, .3) == 1 && _kindAt(0, -.3) == 1) break;
      rot += 2 * pi / _sect;
    }
  }

  /// What lies in front of the ball on floor [f].
  int _kindAt(int f, [double off = 0]) {
    final a = (pi / 2 - rot - off - floors[f].spin * time) % (2 * pi);
    return floors[f].kind[(a / (2 * pi) * _sect).floor() % _sect];
  }

  @override
  void layout() {
    R = min(size.width * .4, size.height * .3);
    unit = min(size.height * .23, R * .95);
  }

  @override
  List<Chip2> chips() => [Chip2('Floors left', '${floors.length - _next}', color: _b)];

  @override
  void onDown(Offset p) => _last = p;
  @override
  void onMove(Offset p) {
    if (_last == null) return;
    final d = (p.dx - _last!.dx) / R * 1.15;
    rot -= d;
    _rotV = -d * 30;
    _last = p;
  }

  @override
  void onUp(Offset p) => _last = null;

  static const _g = 9.5, _jump = 3.1;

  @override
  void update(double dt) {
    if (time < .9) return;
    if (_last == null) {
      rot += _rotV * dt;
      _rotV = approach(_rotV, 0, dt, 7);
    }
    _squash = approach(_squash, 0, dt, 11);
    if (!over) {
      final before = y;
      vy = min(vy + _g * dt, 7.5);
      y += vy * dt;
      // Floor k sits at height k; the ball touches it from above.
      if (vy > 0 && _next < floors.length && before <= _next && y >= _next - .0) _land(_next);
    }
    cam = approach(cam, max(cam, min(y, _next - .6)), dt, 9);
    _trail.insert(0, y);
    if (_trail.length > 9) _trail.removeLast();
  }

  Offset _project(double angle, double h, double r) =>
      Offset(size.width / 2 + cos(angle) * R * r, size.height * .36 + (h - cam) * unit + sin(angle) * R * r * .32);
  Offset get _ballAt => _project(pi / 2, y, .72) - Offset(0, R * .1);

  void _land(int f) {
    final last = f == floors.length - 1;
    final kind = _kindAt(f);
    if (kind == 0) {
      _pass(f);
      return;
    }
    if (_combo >= 3 && !last) {
      _combo = 0;
      fx.shake(13);
      sfx(Sfx.boom);
      buzz(2);
      fx.say('Smash!', _ballAt - const Offset(0, 50), Pal.sun, size: 34);
      _pass(f, smash: true);
      vy = -_jump * .7;
      return;
    }
    y = f.toDouble();
    vy = -_jump;
    _squash = 1;
    _combo = 0;
    if (kind == 2) {
      _lives--;
      _hurtAt = time;
      final a = (pi / 2 - rot - floors[f].spin * time) % (2 * pi);
      floors[f].kind[(a / (2 * pi) * _sect).floor() % _sect] = 1;
      sfx(Sfx.shatter);
      sfx(Sfx.wrong);
      buzz(2);
      fx.shake(14);
      fx.burst(_ballAt, Pal.red, n: 20);
      if (_lives == 0) {
        vy = 0;
        lose('Watch out for the red parts');
      }
      refresh();
      return;
    }
    _splats.add(_Splat(f, pi / 2 - rot - floors[f].spin * time, time));
    if (_splats.length > 24) _splats.removeAt(0);
    fx.burst(_ballAt + Offset(0, R * .08), Pal.sky, n: 6, speed: 90, size: 4);
    if (last) {
      vy = -_jump;
      sfx(Sfx.goal);
      win(stars: _lives == _maxL ? 3 : (_lives > 1 ? 2 : 1), note: '${floors.length} floors down');
    } else {
      sfx(Sfx.bounce);
      buzz();
    }
  }

  void _pass(int f, {bool smash = false}) {
    floors[f].brokenAt = time;
    _next++;
    if (!smash) _combo++;
    sfx(Sfx.merge(min(9, _combo + 1)));
    for (final s in [-1, 1]) fx.burst(_project(pi / 2 + s * .9, f.toDouble(), .9), _b, n: smash ? 14 : 5, speed: smash ? 320 : 150);
    if (_combo > 1) fx.say('+$_combo', _ballAt + Offset(R * .5, -30), Colors.white);
    refresh();
  }

  @override
  bool hint() {
    // Turn the nearest gap to the front.
    if (_next >= floors.length - 1) return false;
    var best = 9.0;
    for (var d = -pi; d < pi; d += pi / 32) {
      if (_kindAt(_next, -d) == 0 && _kindAt(_next, -d + .14) == 0 && _kindAt(_next, -d - .14) == 0 && d.abs() < best.abs()) best = d;
    }
    if (best > 8) return false;
    rot -= best;
    return true;
  }

  @override
  List<Tool> tools() => [hintTool(label: 'Find gap')];

  @override
  void paint(Canvas c) {
    c.save();
    c.clipRect(Offset.zero & size);
    final m = size.width / 2;
    for (var i = 0; i < 26; i++) {
      final z = (i * .618) % 1, x = (i * .377 + .13) % 1 * size.width;
      final yy = ((i * .731) % 1 * 1.2 * size.height - cam * unit * (.15 + z * .25)) % (size.height * 1.1);
      c.drawCircle(Offset(x, yy), 2 + z * 4, fill(alpha(Colors.white, .06 + z * .07)));
    }
    final last = min(floors.length - 1, _next + 4);
    final rise = easeOut(time / .9);
    final pole = Paint()
      ..shader = const LinearGradient(colors: [Color(0xFF6B3A8C), Color(0xFFB07BD8), Color(0xFF5A2E78)])
          .createShader(Rect.fromLTWH(m - R * .26, 0, R * .52, 10));
    if (last == floors.length - 1) {
      c.drawRect(Rect.fromLTRB(m - R * .26, _project(0, last.toDouble(), 0).dy, m + R * .26, size.height), pole);
    } else {
      c.drawRect(Rect.fromLTRB(m - R * .26, _project(0, last.toDouble(), 0).dy, m + R * .26, size.height), pole);
    }
    var ballDone = false;
    for (var f = last; f >= max(0, _next - 2); f--) {
      if (!ballDone && f < _next) {
        _ball(c);
        ballDone = true;
      }
      final h = f + (1 - rise) * (f + 2);
      final fl = floors[f];
      if (fl.brokenAt < 0 || time - fl.brokenAt < .5) _drawFloor(c, f, h, fl.brokenAt < 0 ? 0 : (time - fl.brokenAt) / .5);
      if (fl.brokenAt < 0 || f >= _next) {
        final top = f == 0 ? -60.0 : _project(0, h - 1, 0).dy, bot = _project(0, h, 0).dy;
        c.drawRect(Rect.fromLTRB(m - R * .26, top, m + R * .26, bot), pole);
        c.drawOval(Rect.fromCenter(center: Offset(m, bot), width: R * .52, height: R * .52 * .32), pole);
      }
      if (f == _next && _next > 0) c.drawRect(Rect.fromLTRB(m - R * .26, -60, m + R * .26, _project(0, h - 1, 0).dy + 2), pole);
    }
    if (!ballDone) _ball(c);
    if (time - _hurtAt < .35) c.drawRect(Offset.zero & size, fill(alpha(Pal.red, .35 * (1 - (time - _hurtAt) / .35))));
    c.restore();
  }

  void _drawFloor(Canvas c, int f, double h, double broken) {
    final fl = floors[f], turn = rot + fl.spin * time, thick = R * .11;
    final goal = f == floors.length - 1;
    final fade = 1 - broken;
    const step = 2 * pi / _sect;
    Color colorOf(int s) => goal
        ? (s.isEven ? Colors.white : Pal.mint)
        : fl.kind[s] == 2
            ? const Color(0xFFC2183E)
            : Color.lerp(_a, _b, (f % 5) / 5)!;
    Offset pt(double a, double r) => _project(a, h, r * (1 + broken * .5)) + Offset(0, broken * broken * 60);

    // Walls first (front half and gap edges), then the top.
    for (var s = 0; s < _sect; s++) {
      if (fl.kind[s] == 0) continue;
      final a0 = turn + s * step, col = colorOf(s);
      for (final (edge, other) in [(a0, (s + _sect - 1) % _sect), (a0 + step, (s + 1) % _sect)]) {
        if (fl.kind[other] != 0) continue;
        final p = pt(edge, .26), q = pt(edge, 1);
        c.drawPath(polygon([p, q, q + Offset(0, thick), p + Offset(0, thick)]), fill(alpha(shade(col, -.42), fade)));
      }
    }
    for (var s = 0; s < _sect; s++) {
      if (fl.kind[s] == 0) continue;
      final a0 = turn + s * step, col = colorOf(s);
      final pts = [for (var i = 0; i <= 4; i++) a0 + step * i / 4];
      if (pts.any((a) => sin(a) > 0)) {
        final front = [for (final a in pts) if (sin(a) > -.05) pt(a, 1)];
        if (front.length > 1) {
          c.drawPath(polygon([...front, for (final p in front.reversed) p + Offset(0, thick)]), fill(alpha(shade(col, -.3 + .1 * cos(a0)), fade)));
        }
      }
    }
    for (var s = 0; s < _sect; s++) {
      if (fl.kind[s] == 0) continue;
      final a0 = turn + s * step - .004, col = colorOf(s);
      final outer = [for (var i = 0; i <= 5; i++) pt(a0 + (step + .008) * i / 5, 1)];
      final inner = [for (var i = 5; i >= 0; i--) pt(a0 + (step + .008) * i / 5, .22)];
      c.drawPath(polygon([...outer, ...inner]), fill(alpha(col, fade)));
    }
    for (final sp in _splats) {
      if (sp.floor != f || broken > 0) continue;
      final a = sp.angle + turn, k = backOut((time - sp.at) / .2);
      for (final (da, r, w) in const [(0.0, .72, .13), (.16, .8, .06), (-.17, .66, .07), (-.1, .88, .05), (.12, .58, .05)]) {
        c.drawOval(Rect.fromCenter(center: pt(a + da * k, r), width: R * w * 1.7 * k, height: R * w * .75 * k), fill(alpha(Pal.sky, .8)));
      }
    }
  }

  void _ball(Canvas c) {
    final k = appear(8, step: .08);
    if (k <= 0) return;
    final hot = _combo >= 3, col = hot ? Pal.orange : Pal.sky;
    final p = _ballAt, r = R * .1;
    if (_next < floors.length && !over && _kindAt(_next) != 0) {
      final s = _project(pi / 2, _next.toDouble(), .72);
      final d = clamp01(1 - (_next - y) * .8);
      c.drawOval(Rect.fromCenter(center: s, width: r * 2.2 * d, height: r * .8 * d), fill(alpha(Pal.ink, .3 * d)));
    }
    if (vy > 1) {
      for (final (i, ty) in _trail.indexed) {
        c.drawCircle(Offset(p.dx, p.dy - (y - ty) * unit), r * (1 - i / 10), fill(alpha(i > 2 && hot ? Pal.red : col, .28)));
      }
    }
    at(c, p + Offset(0, _squash * r * .25), k * (1 + _squash * .22), () => ball(c, Offset.zero, r, col, shadow: false), scaleY: k * (1 - _squash * .28));
  }
}

void _thumb(Canvas c, Size s) {
  final m = s.width * .5, R = s.width * .4;
  Offset pt(double y, double a, double r) => Offset(m + cos(a) * R * r, y + sin(a) * R * r * .34);
  void ring(double y, double from, Color col, double h) {
    final a = [for (var i = 0; i <= 40; i++) from + i / 40 * 5];
    final f = [for (final x in a) if (sin(x) > 0) pt(y, x, 1)];
    for (var i = 0; i < f.length - 1; i++) {
      if ((f[i + 1] - f[i]).distance < R * .3) {
        c.drawPath(polygon([f[i], f[i + 1], f[i + 1] + Offset(0, h), f[i] + Offset(0, h)]), fill(shade(col, -.3)));
      }
    }
    c.drawPath(polygon([for (final x in a) pt(y, x, 1), for (final x in a.reversed) pt(y, x, .2)]), fill(col));
  }

  void pole(double y0, double y1) => c.drawRect(
      Rect.fromLTRB(m - R * .24, y0, m + R * .24, y1),
      Paint()
        ..shader = const LinearGradient(colors: [Color(0xFF6B3A8C), Color(0xFFC79BE8), Color(0xFF5A2E78)])
            .createShader(Rect.fromLTRB(m - R * .24, 0, m + R * .24, 1)));
  pole(s.height * .7, s.height);
  ring(s.height * .84, .2, const Color(0xFFFFB86B), s.height * .06);
  pole(s.height * .4, s.height * .84);
  ring(s.height * .48, 2.4, const Color(0xFFFFE0B5), s.height * .06);
  pole(0, s.height * .48);
  ball(c, Offset(m + R * .3, s.height * .42), R * .19, Pal.sky, shadow: false);
}
