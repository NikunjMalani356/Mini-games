import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const towerDef = GameDef(
  id: 'tower',
  title: 'Bouncy Tower',
  color: Color(0xFFD6457F),
  card: Color(0xFF150A2C),
  ink: Color(0xFFFCD32D),
  goal: 'Fall as deep as you can',
  howTo: [
    'Drag left or right to turn the tower.',
    'Let the ball fall through the gaps. Spiked parts cost a heart.',
    'Fall through three floors in a row and the ball turns into a fireball that smashes the next floor.',
    'On a stack, press and hold to smash down through it. Let go before a black part, only a fireball breaks those.',
    'The tower never ends, and it gets harder the deeper you go.',
  ],
  create: TowerGame.new,
  thumb: _thumb,
  pops: true,
  endless: true,
  wide: true,
);

const _sect = 16; // sectors per floor

class _Floor {
  _Floor(this.kind, this.pos, {this.plate = false, this.tone = 0, this.top = false});
  final List<int> kind; // 0 gap, 1 safe, 2 danger

  /// Height, where 1 is the distance between two normal floors.
  final double pos;

  /// One thin disc of a stack that can be smashed; [tone] runs 0 to 1 along it.
  final bool plate, top;
  final double tone;
  double brokenAt = -1;
  double spin = 0;
}

/// A piece of a smashed plate on its way out.
class _Shard {
  _Shard(this.angle, this.pos, this.color, this.at, this.speed, this.spin);
  final double angle, pos, at, speed, spin;
  final Color color;
}

class _Splat {
  _Splat(this.floor, this.angle, this.at);
  final int floor;
  final double angle, at;
}

/// One scenery: the sky from dark to light, the pole, the floors and the spikes.
class _Scene {
  const _Scene(this.sky, this.pole, this.glow, this.floor, this.danger, this.ball, this.look);
  final List<Color> sky; // top, middle, bottom
  final Color pole, glow, floor, danger, ball;
  final int look; // 0 stars, 1 bubbles, 2 embers, 3 snow

  static Color _mix(Color a, Color b, double k) => Color.lerp(a, b, k)!;
  static _Scene lerp(_Scene a, _Scene b, double k) => k <= 0
      ? a
      : k >= 1
          ? b
          : _Scene([for (var i = 0; i < 3; i++) _mix(a.sky[i], b.sky[i], k)], _mix(a.pole, b.pole, k), _mix(a.glow, b.glow, k),
              _mix(a.floor, b.floor, k), _mix(a.danger, b.danger, k), _mix(a.ball, b.ball, k), k < .5 ? a.look : b.look);
}

const _scenes = [
  _Scene([Color(0xFF170A2E), Color(0xFF4B2073), Color(0xFF9A44A8)], Color(0xFF35136B), Color(0xFFB04BFF), Color(0xFFEDE4F7), Color(0xFFFF7A1A),
      Color(0xFF43F0E4), 0),
  _Scene([Color(0xFF03152E), Color(0xFF0B4F86), Color(0xFF27B6CF)], Color(0xFF08306B), Color(0xFF38C6FF), Color(0xFFE0F4FA), Color(0xFFFF5470),
      Color(0xFFFFD84A), 1),
  _Scene([Color(0xFF2A0A1E), Color(0xFF9A2B45), Color(0xFFFFA04D)], Color(0xFF5C1236), Color(0xFFFF6A5E), Color(0xFFFFEBDA), Color(0xFF7A2BE0),
      Color(0xFF4DE1FF), 2),
  _Scene([Color(0xFF041F1C), Color(0xFF0E6B57), Color(0xFF7BD389)], Color(0xFF07433B), Color(0xFF3BF0A8), Color(0xFFE8F8EA), Color(0xFFF2542D),
      Color(0xFFFFE14D), 0),
  _Scene([Color(0xFF0B1038), Color(0xFF3847A8), Color(0xFF9CC4FF)], Color(0xFF1B2473), Color(0xFF7C9BFF), Color(0xFFF1F6FF), Color(0xFFFF4F9A),
      Color(0xFFFFB03B), 3),
  _Scene([Color(0xFF2B0730), Color(0xFFA02A78), Color(0xFFFF9FB0)], Color(0xFF5B1056), Color(0xFFFF6FD0), Color(0xFFFFEAF3), Color(0xFF2F6BFF),
      Color(0xFF6BFFB0), 0),
];

class TowerGame extends MiniGame {
  final floors = <_Floor>[];
  final _splats = <_Splat>[];
  double rot = 0, _rotV = 0, y = -.6, vy = 0, cam = -.6;
  late double R, unit;
  int _next = 0, _combo = 0, _gapAt = 2, _gapW = 0;
  int _score = 0, _floorsMade = 0, _untilStack = 3;

  // Stacks: hold to dive. Heat builds up while smashing and ends in a fireball.
  final _shards = <_Shard>[];
  bool _dive = false, _auto = false, _taught = false;
  double _heat = 0, _fireUntil = -1;
  bool get _onStack => floors[_next].plate;
  bool get _fire => time < _fireUntil;
  late int _lives, _maxL;
  Offset? _last;
  double _squash = 0, _hurtAt = -9;
  final _trail = <double>[];
  int _scene0 = 0;
  _Scene _sc = _scenes[0];
  Rect _screen = Rect.zero;

  @override
  Color get bg => const Color(0xFF2A1240);
  @override
  bool get fullScreen => true;
  @override
  bool get realtime => true;
  @override
  int get lives => _lives;
  @override
  int get maxLives => _maxL;
  @override
  int get softScore => _score;

  @override
  void start() {
    _lives = _maxL = 3 - spec.diff.index ~/ 2;
    _scene0 = rng.nextInt(_scenes.length);
    _grow();
    // Start above solid ground.
    rot = 0;
    for (var s = 0; s < _sect; s++) {
      if (_kindAt(0) == 1 && _kindAt(0, .3) == 1 && _kindAt(0, -.3) == 1) break;
      rot += 2 * pi / _sect;
    }
  }

  /// How hard floor [i] is, 0 to 1: rising from the mode's own start towards
  /// its limit, with three easy floors after every tenth.
  double _hard(int i) {
    final d = spec.diff, rest = i > 9 && i % 10 < 3 ? .14 : 0;
    return clamp01(d.lo + (min(1, d.hi + .12) - d.lo) * (1 - exp(-i / 45)) - rest);
  }

  /// Keeps the tower built well below the ball.
  void _grow() {
    while (floors.length < _next + 12 || floors.last.pos < floors[_next].pos + 8) {
      final i = _floorsMade, t = _hard(i);
      if (_untilStack-- == 0) {
        _untilStack = 3 + rng.nextInt(2);
        _growStack(t);
        continue;
      }
      final k = List.filled(_sect, 1), above = _gapAt, wide = _gapW, afterStack = i > 0 && floors.last.plate;
      final gap = max(2, 5 - (t * 2.4).round() - (i % 5 == 4 ? 1 : 0));
      if (i > 0) _gapAt = (_gapAt + 2 + rng.nextInt(_sect - 4)) % _sect;
      _gapW = gap;
      if (i > 0 && !afterStack) {
        final danger = min(_sect - gap - 4, (t * 7.5 + rng.nextDouble() * 1.5).floor());
        for (var d = 0, tries = 0; d < danger && tries < 40; tries++) {
          final s = (_gapAt + gap + rng.nextInt(_sect - gap)) % _sect;
          if (k[s] != 1) continue;
          // Straight below the last gap it stays safe until the tower gets hard.
          if (t < .6 && (s - above) % _sect < wide) continue;
          k[s] = 2;
          d++;
        }
      }
      for (var g = 0; g < gap; g++) k[(_gapAt + g) % _sect] = 0;
      if (rng.nextDouble() < .25 && gap > 2) k[(_gapAt + 8) % _sect] = 0;
      floors.add(_Floor(k, i == 0 ? 0 : floors.last.pos + 1)
        ..spin = t > .62 && i > 3 && i % 4 == 2 && !afterStack ? (rng.nextBool() ? .5 : -.5) * t : 0);
      _floorsMade++;
    }
  }

  static const _plateGap = .15;

  /// A turning stack of thin plates. The black parts line up in a slow twist,
  /// so there is always a moment to dive.
  void _growStack(double t) {
    final n = 16 + (t * 16).round() + rng.nextInt(7), spin = (rng.nextBool() ? 1 : -1) * (1.1 + t * 1.1);
    final black = (1.5 + t * 5).round(), blocks = t > .45 ? 2 : 1, twist = rng.nextInt(3) - 1;
    final base = floors.last.pos + 1;
    var from = rng.nextInt(_sect);
    for (var j = 0; j < n; j++) {
      final k = List.filled(_sect, 1);
      if (j % 7 == 6) from += 3 + rng.nextInt(4); // The pattern jumps now and then.
      if (j > 1) {
        for (var b = 0; b < blocks; b++) {
          final w = max(1, black ~/ blocks);
          for (var g = 0; g < w; g++) k[(from + (j ~/ 2) * twist + b * _sect ~/ blocks + g) % _sect] = 2;
        }
      }
      floors.add(_Floor(k, base + j * _plateGap, plate: true, tone: j / n, top: j == 0)..spin = spin);
    }
  }

  /// What lies in front of the ball on floor [f].
  int _kindAt(int f, [double off = 0]) {
    final a = (pi / 2 - rot - off - floors[f].spin * time) % (2 * pi);
    return floors[f].kind[(a / (2 * pi) * _sect).floor() % _sect];
  }

  @override
  void layout() {
    R = min(size.width * .385, (size.height + 150) * .24);
    unit = R * _gapH;
  }

  @override
  void onDown(Offset p) {
    _last = p;
    if (_onStack) _dive = true;
  }

  @override
  void onMove(Offset p) {
    if (_last == null) return;
    if (_onStack) {
      _last = p; // Here the stack turns by itself.
      return;
    }
    final d = (p.dx - _last!.dx) / R * 1.15;
    rot -= d;
    _rotV = -d * 30;
    _last = p;
  }

  @override
  void onUp(Offset p) {
    _last = null;
    _dive = false;
  }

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
      // Slowly faster with depth.
      dt *= 1 + .22 * (1 - exp(-_floorsMade / 60));
      final before = y;
      if ((_dive || _auto) && _onStack && floors[_next].pos - y < 1) {
        vy = 3.4;
      } else {
        vy = min(vy + _g * dt, 7.5);
        _heat = max(0, _heat - dt * 1.2);
      }
      y += vy * dt;
      // The ball touches the next floor from above; a dive may take several plates.
      if (vy > 0 && before <= floors[_next].pos + .001) {
        for (var i = 0; i < 4 && !over && vy > 0 && y >= floors[_next].pos; i++) _land(_next);
      }
    }
    _shards.removeWhere((e) => time - e.at > .55);
    cam = approach(cam, max(cam, min(y, floors[_next].pos - .6)), dt, 9);
    _trail.insert(0, y);
    if (_trail.length > 9) _trail.removeLast();
  }

  // ---- Camera ----
  // The tower has radius 1 and [_gapH] between floors. The camera hangs above
  // the ball, [_camZ] in front of the axis, and looks down by [_pitch].

  static const _gapH = 1.72, _camZ = 5.4, _camUp = 4.15, _pitch = .77, _pole = .44, _thick = .2, _ballR = .135;
  static final _cp = cos(_pitch), _sp = sin(_pitch);

  /// Distance of the ball's floor, where one unit is [R] pixels wide.
  static final _d0 = _camZ * _cp + _camUp * _sp;

  /// The floor that stays at the same place on the screen.
  double get _focus => cam + .6;

  double _depth(double dh, double z) => (_camZ - z) * _cp + (_camUp + dh) * _sp;

  /// World point to screen; [dy] is measured down from the focused floor.
  Offset _view(double x, double dy, double z) {
    final d = max(.6, _depth(dy, z)), f = R * _d0;
    final v = (_camUp + dy) * _cp - (_camZ - z) * _sp, v0 = _camUp * _cp - _camZ * _sp;
    final h = _screen.isEmpty ? size.height : _screen.height, top = _screen.isEmpty ? 0.0 : _screen.top;
    return Offset(size.width / 2 + f * x / d, top + h * .39 + f * (v / d - v0 / _d0));
  }

  double _down(double floor) => (floor - _focus) * _gapH;
  Offset _project(double angle, double h, double r) => _view(cos(angle) * r, _down(h), sin(angle) * r);
  Offset get _ballAt => _view(0, _down(y) - _ballR, .72);

  void _land(int f) {
    final kind = _kindAt(f);
    if (floors[f].plate) return _landPlate(f, kind);
    if (kind == 0) {
      _pass(f);
      return;
    }
    if (_combo >= 3) {
      _combo = 0;
      fx.shake(13);
      sfx(Sfx.boom);
      buzz(2);
      fx.say('Smash!', _ballAt - const Offset(0, 50), Pal.sun, size: 34);
      _pass(f, smash: true);
      vy = -_jump * .7;
      return;
    }
    y = floors[f].pos;
    vy = -_jump;
    _squash = 1;
    _combo = 0;
    if (kind == 2) {
      final a = (pi / 2 - rot - floors[f].spin * time) % (2 * pi);
      floors[f].kind[(a / (2 * pi) * _sect).floor() % _sect] = 1;
      _hurt('Watch out for the spikes');
      return;
    }
    _splats.add(_Splat(f, pi / 2 - rot - floors[f].spin * time, time));
    if (_splats.length > 24) _splats.removeAt(0);
    fx.burst(_ballAt + Offset(0, R * .1), _sc.ball, n: 7, speed: 110, size: 4);
    sfx(Sfx.bounce);
    buzz();
  }

  void _hurt(String why) {
    _lives--;
    _hurtAt = time;
    sfx(Sfx.shatter);
    sfx(Sfx.wrong);
    buzz(2);
    fx.shake(14);
    fx.burst(_ballAt, Pal.red, n: 20);
    if (_lives == 0) {
      vy = 0;
      lose(why);
    }
    refresh();
  }

  void _landPlate(int f, int kind) {
    final fl = floors[f], diving = _dive || _auto;
    if (diving && kind == 2 && !_fire && !_auto) {
      // Black parts hold. The ball is thrown back and the finger has to lift.
      _dive = false;
      _heat = 0;
      y = fl.pos;
      vy = -_jump;
      _squash = 1;
      _hurt('Only a fireball breaks black parts');
      return;
    }
    if (!diving) {
      y = fl.pos;
      vy = -_jump * .86;
      _squash = 1;
      _combo = 0;
      sfx(Sfx.bounce);
      buzz();
      fx.burst(_ballAt + Offset(0, R * .1), _sc.ball, n: 5, speed: 90, size: 4);
      if (!_taught) {
        _taught = true;
        host.toast('Press and hold to smash the stack');
      }
      return;
    }
    fl.brokenAt = time;
    _next++;
    _score++;
    _heat = min(1, _heat + .1);
    if (_heat >= 1 && !_fire) {
      _fireUntil = time + 1.6;
      _heat = 0;
      sfx(Sfx.boom);
      fx.say('Fireball!', _ballAt - const Offset(0, 60), Pal.sun, size: 32);
    }
    final turn = rot + fl.spin * time;
    for (var i = 0; i < 6; i++) {
      final a = turn + i * pi / 3;
      if (sin(a).abs() > .75) continue; // Nothing flies across the ball and the pole.
      _shards.add(_Shard(a, fl.pos, kind == 2 && i.isEven ? _black : _plateColor(fl), time, .9 + rng.nextDouble() * .9, (rng.nextDouble() - .5) * 11));
    }
    if (_shards.length > 60) _shards.removeRange(0, _shards.length - 60);
    sfx(Sfx.merge(min(9, (fl.tone * 10).floor())), volume: .55);
    if (f.isEven) buzz();
    _grow();
    host.submitBest(_score);
    if (!floors[_next].plate) {
      // Through: a free fall to the next floor.
      _dive = _auto = false;
      _fireUntil = -1;
      _heat = 0;
      _score += 10;
      host.submitBest(_score);
      vy = 2;
      fx.shake(10);
      sfx(Sfx.goal);
      fx.say('Stack smashed! +10', _ballAt - const Offset(0, 70), Colors.white, size: 26);
    }
    refresh();
  }

  void _pass(int f, {bool smash = false}) {
    floors[f].brokenAt = time;
    _next++;
    _grow();
    if (!smash) _combo++;
    final gain = smash ? 2 : max(1, _combo), mark = _score ~/ 50;
    _score += gain;
    host.submitBest(_score);
    if (_score ~/ 50 > mark) {
      sfx(Sfx.goal);
      fx.say('${_score ~/ 50 * 50}!', _view(0, -1.1, 0), Pal.sun, size: 36);
    }
    sfx(Sfx.merge(min(9, _combo + 1)));
    for (final s in [-1, 1]) fx.burst(_project(pi / 2 + s * .9, floors[f].pos, .9), _sc.floor, n: smash ? 14 : 5, speed: smash ? 320 : 150);
    if (_combo > 1) fx.say('+$_combo', _ballAt + Offset(R * .5, -30), Colors.white);
    refresh();
  }

  @override
  bool hint() {
    if (_onStack) {
      // Straight through, black parts included.
      _auto = true;
      _fireUntil = time + 9;
      return true;
    }
    // Turn the nearest gap to the front.
    var best = 9.0;
    for (var d = -pi; d < pi; d += pi / 32) {
      if (_kindAt(_next, -d) == 0 && _kindAt(_next, -d + .14) == 0 && _kindAt(_next, -d - .14) == 0 && d.abs() < best.abs()) best = d;
    }
    if (best > 8) return false;
    rot -= best;
    return true;
  }

  @override
  List<Tool> tools() => [hintTool(label: floors[_next].plate ? 'Fireball' : 'Find gap')];

  // ---- Painting ----

  @override
  void paint(Canvas c) {} // Everything is in the world behind the header.

  @override
  void paintWorld(Canvas c, Rect screen) {
    _screen = screen;
    final at = _scene0 + max(0.0, cam) / 4.5, k = at - at.floor();
    _sc = _Scene.lerp(_scenes[at.floor() % _scenes.length], _scenes[(at.floor() + 1) % _scenes.length], easeInOut((k - .45) / .55));
    _sky(c, screen);
    _tower(c);
    if (time - _hurtAt < .35) c.drawRect(screen, fill(alpha(Pal.red, .35 * (1 - (time - _hurtAt) / .35))));

    // The score, written on the pole.
    final n = _score, pulse = _next == 0 ? 0.0 : clamp01(1 - (time - floors[_next - 1].brokenAt) * 4);
    final big = min(46.0, size.height * .085), top = Offset(size.width / 2, big * .62);
    text(c, '$n', top + const Offset(0, 3), big * (1 + .25 * pulse), const Color(0x59000000));
    text(c, '$n', top, big * (1 + .25 * pulse), Colors.white);
    text(c, 'SCORE', top + Offset(0, big * .68), 10.5, alpha(Colors.white, .75));
    if (_onStack || _heat > 0) _heatRing(c);
  }

  /// Floors, stacks, pole and ball.
  void _tower(Canvas c) {
    final first = max(0, _next - 1), here = floors[_next].pos;
    var deep = _next;
    while (deep < floors.length - 1 && floors[deep + 1].pos < here + 7) deep++;
    final rise = easeOut(time / 1.1);
    double at0(int f) => floors[f].pos + (1 - rise) * (2 + (floors[f].pos - here) * .8);
    // From the deepest floor up, each one followed by the pole standing on it.
    _polePart(c, at0(deep), at0(deep) + 4);
    for (var f = deep; f >= first; f--) {
      final fl = floors[f], gone = fl.brokenAt >= 0;
      if (gone) {
        if (f == _next - 1) {
          _paintShards(c);
          _ball(c);
        }
        final t = (time - fl.brokenAt) / .5;
        if (t < 1 && !fl.plate) {
          _floor(c, f, fl.pos, t);
          _polePart(c, _focus - 2.9, fl.pos + t * t * .8 / _gapH); // Hides the back of the falling floor.
        }
        continue;
      }
      final covered = fl.plate && f > _next && floors[f - 1].plate;
      if (covered) {
        _plateEdge(c, fl, at0(f));
      } else {
        _floor(c, f, at0(f), 0);
        _polePart(c, f == _next ? _focus - 2.9 : at0(f - 1), at0(f));
      }
    }
    if (_next == 0) {
      _paintShards(c);
      _ball(c);
    }
  }

  /// A frozen moment of the game for the menu: the fireball diving into a stack.
  void still(Canvas c, Size s) {
    size = s;
    _screen = Offset.zero & s;
    R = s.shortestSide * .345;
    unit = R * _gapH;
    time = 5;
    cam = -.6;
    y = -.2;
    vy = 4;
    rot = .5;
    _fireUntil = 9;
    _sc = const _Scene([Color(0xFF150A2C), Color(0xFF23104A), Color(0xFF3A1A6B)], Color(0xFF3A1575), Color(0xFFB04BFF), Color(0xFFEDE4F7),
        Color(0xFFFF7A1A), Color(0xFF43F0E4), 0);
    if (floors.isEmpty) {
      for (var j = 0; j < 9; j++) {
        floors.add(_Floor([for (var k = 0; k < _sect; k++) j > 3 && j < 8 && (k + j ~/ 2 + 12) % _sect < 3 ? 2 : 1], j * _plateGap, plate: true, tone: j / 9));
      }
      floors.add(_Floor([for (var k = 0; k < _sect; k++) k < 3 ? 0 : (k < 5 ? 2 : 1)], 2.1));
      floors.add(_Floor([for (var k = 0; k < _sect; k++) k > 6 && k < 11 ? 0 : 1], 3.1));
      for (final (a, h, t, sp) in const [(-.2, -.1, .2, 3.0), (.35, -.25, .27, -4.0), (3.3, -.1, .2, -3.0), (2.75, -.3, .28, 4.0), (.05, -.45, .33, 5.0), (3.1, -.5, .34, -5.0)]) {
        _shards.add(_Shard(a, h, _plateColor(floors[0]), time - t, .5 + t, sp));
      }
    }
    _trail
      ..clear()
      ..addAll([for (var i = 0; i < 6; i++) y - i * .085]);
    if (artLayer == Art.front) {
      // Pieces of the broken plates fly over the frame.
      final col = _plateColor(floors[0]);
      for (final (x, y, k, turn) in const [(.005, .6, .13, -.35), (.975, .4, .115, .5), (.8, 1.03, .105, -.15)]) {
        final piece = polygon([const Offset(-1, -.2), const Offset(-.2, -.62), const Offset(1, -.3), const Offset(.72, .42), const Offset(-.62, .5)]);
        at(c, Offset(x * s.width, y * s.height), k * s.shortestSide, () {
          c.drawPath(piece.shift(const Offset(-.04, .3)), fill(shade(col, -.38)));
          c.drawPath(piece, fill(shade(col, .1)));
        }, angle: turn);
      }
      return;
    }
    c.save();
    c.clipRect(_screen);
    c.drawRect(
        _screen,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _sc.sky, stops: const [0, .45, 1]).createShader(_screen));
    for (var i = 0; i < 22; i++) {
      final p = Offset((i * .377 + .07) % 1 * s.width, (.12 + (i * .731) % .88) * s.height), rad = s.shortestSide * (.004 + i % 4 * .003);
      c.drawCircle(p, rad * 2.6, fill(alpha(_sc.glow, .16)));
      c.drawCircle(p, rad, fill(alpha(i % 3 == 0 ? _sc.ball : Colors.white, .75)));
    }
    _tower(c);
    // The pole rises out of the dark, so the picture has no hard top edge.
    final top = Rect.fromLTWH(0, 0, s.width, s.height * .34);
    c.drawRect(
        top,
        Paint()
          ..shader =
              LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_sc.sky[0], alpha(_sc.sky[0], 0)]).createShader(top));
    c.restore();
  }

  void _sky(Canvas c, Rect s) {
    c.drawRect(
        s,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _sc.sky, stops: const [0, .5, 1]).createShader(s));
    // Soft beams of light that turn with the tower.
    for (var i = 0; i < 6; i++) {
      final x = s.left + ((i * .19 + rot * .05 + (i.isEven ? 1 : -1) * time * .004) % 1.15 - .08) * s.width, w = s.width * (.1 + i % 3 * .05);
      final b = Rect.fromLTWH(x - w, s.top, w * 2, s.height);
      c.drawRect(
          b,
          Paint()
            ..shader = LinearGradient(colors: [alpha(_sc.glow, 0), alpha(_sc.sky[2], .17), alpha(_sc.glow, 0)]).createShader(b));
    }
    for (var i = 0; i < 46; i++) {
      final z = (i * .618 + .1) % 1, side = i * .377 + .13;
      final sway = sin(time * (.5 + z) + i) * (_sc.look == 3 ? 14 : 5);
      final x = s.left + ((side + rot * (.02 + z * .05)) % 1) * s.width + sway;
      final lift = switch (_sc.look) { 1 => -time * (14 + z * 26), 2 => -time * (22 + z * 40), 3 => time * (12 + z * 24), _ => 0.0 };
      final yy = s.top + ((i * .731 % 1) * s.height * 1.1 - cam * unit * (.12 + z * .3) + lift) % (s.height * 1.1) - s.height * .05;
      final p = Offset(x, yy), rad = 1.2 + z * z * 5, blink = .55 + .45 * sin(time * (1 + z * 2) + i * 2.1);
      final col = i % 4 == 0 ? shade(_sc.ball, .35) : shade(_sc.glow, .55);
      switch (_sc.look) {
        case 1:
          c.drawCircle(p, rad * 1.5, stroke(alpha(Colors.white, .16 + z * .2), 1.3));
          c.drawCircle(p + Offset(-rad * .5, -rad * .5), rad * .3, fill(alpha(Colors.white, .5)));
        case 2:
          c.drawCircle(p, rad * 1.5, fill(alpha(const Color(0xFFFFB347), .1 * blink)));
          c.drawOval(Rect.fromCenter(center: p, width: rad * .7, height: rad * 1.3), fill(alpha(const Color(0xFFFFE0A0), .75 * blink)));
        case 3:
          c.drawCircle(p, rad * 1.3, fill(alpha(Colors.white, .1)));
          c.drawCircle(p, rad * .75, fill(alpha(Colors.white, .5)));
        default:
          c.drawCircle(p, rad * 2.1, fill(alpha(col, .07 + .05 * blink)));
          c.drawCircle(p, rad * 1.25, fill(alpha(col, .13 * blink + .05)));
          c.drawCircle(p, rad * .5, fill(alpha(col, .9 * blink)));
      }
    }
  }

  /// The pole between two heights: dark in front, glowing along its edges.
  void _polePart(Canvas c, double from, double to) {
    final a = _down(from), b = _down(to);
    if (b <= a) return;
    const edge = [1.0, .99, .977, .96, .94, .915, .885, .85, .81, .76, .7, .63, .55];
    Offset pt(double side, double x, double dy) {
      final ang = acos(x.clamp(-1.0, 1.0)) * .985;
      return _view(side * cos(ang) * _pole, dy, sin(ang) * _pole);
    }

    final near = fog(_sc.pole, to), rim = fog(_sc.glow, to);
    // Nested slabs, each a little narrower and darker, leave no seams.
    for (var i = 0; i < edge.length; i++) {
      final x = edge[i], k = 1 - i / (edge.length - 1);
      final pts = <Offset>[pt(-1, x, a), pt(1, x, a)];
      for (var j = 0; j <= 10; j++) {
        final q = x * (1 - j / 5);
        pts.add(pt(q < 0 ? -1 : 1, q.abs(), b));
      }
      c.drawPath(polygon(pts), fill(i == 0 ? shade(rim, .25) : Color.lerp(near, rim, k * k)!));
    }
  }

  /// Deep floors sink into the light at the bottom.
  Color fog(Color col, double floor) => Color.lerp(col, _sc.sky[2], clamp01((floor - _focus - .4) / 9) * .62)!;

  void _floor(Canvas c, int f, double h, double broken) {
    final fl = floors[f], turn = rot + fl.spin * time, dy = _down(h) + broken * broken * .8;
    final out = 1 + broken * .45, vis = 1 - broken;
    const step = 2 * pi / _sect;
    Offset pt(double a, double r, [double low = 0]) => _view(cos(a) * r * out, dy + (fl.plate ? low * .8 : low), sin(a) * r * out);

    // Join neighboring sectors of one kind into arcs.
    final runs = <(double, double, int, bool, bool)>[]; // from, to, kind, gap before, gap after
    int kindOf(int s) => fl.kind[s % _sect];
    var s0 = 0;
    while (s0 < _sect && kindOf(s0) == kindOf(s0 + _sect - 1)) s0++;
    if (s0 == _sect) {
      if (kindOf(0) != 0) runs.add((turn, turn + 2 * pi, kindOf(0), false, false));
    } else {
      for (var s = s0; s < s0 + _sect;) {
        var e = s;
        while (e < s0 + _sect && kindOf(e) == kindOf(s)) e++;
        if (kindOf(s) != 0) runs.add((turn + s * step, turn + e * step, kindOf(s), kindOf(s + _sect - 1) == 0, kindOf(e) == 0));
        s = e;
      }
    }

    Iterable<double> arc(double a, double b) sync* {
      final n = max(2, ((b - a) / .11).ceil());
      for (var i = 0; i <= n; i++) yield a + (b - a) * i / n;
    }

    final light = fog(fl.plate ? _plateColor(fl) : _sc.floor, h), spike = fog(fl.plate ? _black : _sc.danger, h);
    Color base(int k) => k == 2 ? spike : light;
    Color side(int k) => k == 2 || fl.plate ? shade(base(k), -.3) : Color.lerp(shade(light, -.12), _sc.glow, .24)!;

    // Cut faces look into the gaps.
    for (final (a, b, k, open0, open1) in runs) {
      for (final (ang, show) in [(a, open0 && cos(a) < .02), (b, open1 && cos(b) > -.02)]) {
        if (!show) continue;
        c.drawPath(polygon([pt(ang, _pole), pt(ang, 1), pt(ang, 1, _thick), pt(ang, _pole, _thick)]), fill(alpha(shade(side(k), -.1), vis)));
      }
    }
    // Outer wall, where it faces the camera.
    final wallTop = pt(pi / 2, 1).dy, wallLow = pt(pi / 2, 1, _thick).dy;
    final box = Rect.fromLTRB(0, wallTop - R * .35, 10, wallLow + 1);
    for (final (a, b, k, _, _) in runs) {
      var part = <double>[];
      void flush() {
        if (part.length > 1) {
          final col = side(k);
          c.drawPath(
              polygon([for (final x in part) pt(x, 1), for (final x in part.reversed) pt(x, 1, _thick)]),
              Paint()
                ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [alpha(shade(col, .12), vis), alpha(shade(col, -.12), vis)])
                    .createShader(box));
        }
        part = [];
      }

      for (final x in arc(a, b)) {
        sin(x) > .12 ? part.add(x) : flush();
      }
      flush();
    }
    // Tops.
    final whole = Path();
    final topBox = Rect.fromPoints(pt(pi, 1), pt(0, 1)).inflate(R * .6);
    for (final (a, b, k, _, _) in runs) {
      final path = polygon([for (final x in arc(a, b)) pt(x, 1), for (final x in arc(a, b).toList().reversed) pt(x, _pole - .03)]);
      if (k != 2) whole.addPath(path, Offset.zero);
      final col = base(k);
      c.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [alpha(shade(col, -.1), vis), alpha(shade(col, .22), vis)])
                .createShader(topBox));
    }
    // Light catching the front rim, dark where a piece meets the next.
    for (final (a, b, k, open0, _) in runs) {
      final rim = Path();
      var down = false;
      for (final x in arc(a, b)) {
        final on = sin(x) > .12;
        if (on) {
          final q = pt(x, .992);
          down ? rim.lineTo(q.dx, q.dy) : rim.moveTo(q.dx, q.dy);
        }
        down = on;
      }
      c.drawPath(rim, stroke(alpha(k == 2 && !fl.plate ? shade(_warm(spike), .4) : Colors.white, (k == 2 && fl.plate ? .3 : .85) * vis), R * .013));
      if (!open0 && b - a < 6.2) c.drawLine(pt(a, _pole), pt(a, 1), stroke(alpha(shade(side(k), -.2), .6 * vis), R * .012));
      if (k == 2 && broken == 0 && !fl.plate) _spikes(c, a, b, pt, spike, h - _focus > 4);
    }
    if (broken > 0) return;
    if (_splats.any((e) => e.floor == f)) {
      c.save();
      c.clipPath(whole);
      for (final (n, sp) in _splats.indexed) {
        if (sp.floor == f) _splat(c, sp, n, turn, pt);
      }
      c.restore();
    }
  }

  static const _black = Color(0xFF221C2E);

  /// The colors run from the ball's towards the glow of the scenery.
  Color _plateColor(_Floor f) =>
      HSVColor.lerp(HSVColor.fromColor(shade(_sc.ball, -.06)), HSVColor.fromColor(shade(_sc.glow, -.04)), f.tone)!.toColor();

  /// A plate below another one shows only its rim.
  void _plateEdge(Canvas c, _Floor fl, double h) {
    final turn = rot + fl.spin * time, dy = _down(h), light = fog(_plateColor(fl), h), dark = fog(_black, h);
    const step = 2 * pi / _sect;
    var s = 0;
    while (s < _sect && fl.kind[s] == fl.kind[(s + _sect - 1) % _sect]) s++;
    for (var i = s % _sect, end = i + _sect; i < end;) {
      final k = fl.kind[i % _sect];
      var e = i;
      while (e < end && fl.kind[e % _sect] == k) e++;
      final a = turn + i * step, b = turn + e * step, n = max(2, ((b - a) / .16).ceil());
      final top = <Offset>[], inner = <Offset>[], low = <Offset>[];
      void flush() {
        if (top.length > 1) {
          final col = k == 2 ? dark : light;
          c.drawPath(polygon([...top, ...low.reversed]), fill(shade(col, -.24)));
          c.drawPath(polygon([...top, ...inner.reversed]), fill(shade(col, .14)));
        }
        top.clear();
        inner.clear();
        low.clear();
      }

      for (var j = 0; j <= n; j++) {
        final x = a + (b - a) * j / n;
        if (sin(x) < .02) {
          flush();
          continue;
        }
        top.add(_view(cos(x), dy, sin(x)));
        inner.add(_view(cos(x) * .84, dy, sin(x) * .84));
        low.add(_view(cos(x), dy + _thick * .8, sin(x)));
      }
      flush();
      i = e;
    }
  }

  /// Pieces of plates flying out and tumbling away.
  void _paintShards(Canvas c) {
    for (final e in _shards) {
      final t = (time - e.at) / .55, small = 1 - .35 * t, out = t * e.speed * 1.9, dy = _down(e.pos) - .7 * t + 2.2 * t * t;
      Offset q(double a, double r) => _view(cos(e.angle + a) * r + cos(e.angle) * out, dy, sin(e.angle + a) * r + sin(e.angle) * out);
      final w = .4 * small, pts = [q(-w, .62), q(-w, .97), q(0, 1), q(w, .97), q(w, .62)], m = q(0, .8);
      final tall = cos(e.spin * t), turn = e.spin * t * .5;
      final path = polygon([
        for (final p in pts) m + Offset((p.dx - m.dx) * cos(turn) - (p.dy - m.dy) * sin(turn), ((p.dx - m.dx) * sin(turn) + (p.dy - m.dy) * cos(turn)) * tall),
      ]);
      c.drawPath(path, fill(alpha(shade(e.color, tall < 0 ? -.25 : .08), clamp01(1.9 - t * 1.9))));
    }
  }

  /// Fills up while the ball smashes; full means fireball.
  void _heatRing(Canvas c) {
    final k = _fire ? clamp01((_fireUntil - time) / 1.6) : _heat;
    if (k <= .02) return;
    final p = _ballAt + Offset(R * .42, -R * .3), r = R * .13;
    c.drawCircle(p, r, stroke(const Color(0x66000000), r * .42));
    c.drawArc(Rect.fromCircle(center: p, radius: r), -pi / 2, 2 * pi * k, false, stroke(_fire ? Pal.red : Pal.sun, r * .42));
  }

  Color _warm(Color c) => Color.lerp(c, const Color(0xFFFFE27A), .5)!;

  void _spikes(Canvas c, double a, double b, Offset Function(double, double, [double]) pt, Color col, bool far) {
    final cones = <(double, double)>[];
    for (final (i, r) in const [.56, .69, .81, .92].indexed) {
      final n = max(1, ((b - a) * r / .15).floor());
      for (var j = 0; j < n; j++) cones.add((a + (b - a) * (j + (i.isEven ? .5 : .32)) / n, r));
    }
    cones.sort((p, q) => (sin(p.$1) * p.$2).compareTo(sin(q.$1) * q.$2)); // back to front
    final dark = Path(), lit = Path();
    for (final (x, r) in cones) {
      final o = pt(x, r), tip = pt(x, r, -.1), half = R * (far ? .018 : .03);
      dark
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(o.dx + half, o.dy)
        ..quadraticBezierTo(o.dx, o.dy + half * 1.1, o.dx - half, o.dy)
        ..close();
      if (far) continue;
      lit
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(o.dx - half * .1, o.dy + half * .5)
        ..quadraticBezierTo(o.dx - half * .7, o.dy + half * .4, o.dx - half, o.dy)
        ..close();
    }
    c.drawPath(dark, fill(shade(col, -.2)));
    c.drawPath(lit, fill(shade(col, .3)));
  }

  /// Paint thrown on the floor, lying flat in perspective.
  void _splat(Canvas c, _Splat sp, int n, double turn, Offset Function(double, double, [double]) pt) {
    final k = backOut((time - sp.at) / .22), a = sp.angle + turn, col = alpha(_sc.ball, .92);
    Offset flat(double u, double v) {
      // Local offsets along the radius and across it, back to polar.
      final x = .72 + u, r = sqrt(x * x + v * v);
      return pt(a + atan2(v, x), r);
    }

    final path = Path();
    const arms = 9;
    for (var i = 0; i <= arms * 8; i++) {
      final t = i / (arms * 8) * 2 * pi, arm = (i ~/ 8) % arms;
      final long = .13 + .085 * ((sin(arm * 12.9 + sp.angle * 7) + 1) / 2);
      final r = k * (.085 + (long - .085 + .015) * pow((1 - cos(i / 8 * 2 * pi)) / 2, .42));
      final q = flat(cos(t) * r, sin(t) * r);
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    c.drawPath(path..close(), fill(col));
    for (var i = 0; i < 4; i++) {
      final t = sp.angle * 3 + i * 1.7, d = (.2 + i * .018) * k, o = flat(cos(t) * d, sin(t) * d);
      c.drawOval(Rect.fromCenter(center: o, width: R * .05 * k, height: R * .034 * k), fill(col));
    }
  }

  void _ball(Canvas c) {
    final k = appear(10, step: .08);
    if (k <= 0) return;
    final hot = _combo >= 3 || _fire, col = hot ? Pal.orange : _sc.ball;
    final p = _ballAt, r = R * _ballR;
    if (!over && _kindAt(_next) != 0) {
      final s = _project(pi / 2, floors[_next].pos, .72), d = clamp01(1 - (floors[_next].pos - y) * .9);
      c.drawOval(Rect.fromCenter(center: s, width: r * 2.1 * d, height: r * 1.25 * d), fill(alpha(const Color(0xFF1B0B33), .22 * d)));
    }
    // Glow and falling trail.
    c.drawCircle(
        p,
        r * 2.3,
        Paint()..shader = RadialGradient(colors: [alpha(col, hot ? .6 : .38), alpha(col, 0)]).createShader(Rect.fromCircle(center: p, radius: r * 2.3)));
    final speed = clamp01(vy.abs() / 6);
    if (vy > .8) {
      final long = r * (1.5 + 4.5 * clamp01(vy / 6));
      for (final (x, l) in const [(-.55, .7), (0.0, 1.0), (.55, .75)]) {
        final b = Rect.fromLTWH(p.dx + x * r - r * .13, p.dy - long * l, r * .26, long * l);
        c.drawRect(
            b,
            Paint()
              ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [alpha(col, 0), alpha(shade(col, .4), .75)]).createShader(b));
      }
      for (var i = 0; i < 3; i++) {
        final t = (time * 2.3 + i / 3) % 1;
        c.drawCircle(p + Offset(sin(i * 2.4 + 1) * r, -r - long * t * .8), r * .1 * (1 - t), fill(alpha(Colors.white, .9 * (1 - t))));
      }
    }
    if (hot) {
      for (final (i, ty) in _trail.indexed) {
        c.drawCircle(Offset(p.dx + sin(time * 30 + i) * i * .6, p.dy - (y - ty).clamp(0, 9) * unit * .8), r * (1 - i / 10), fill(alpha(i > 2 ? Pal.red : Pal.sun, .3)));
      }
    }
    // Long while it moves fast, flat when it lands.
    final tall = 1 + .24 * speed * (1 - _squash) - .3 * _squash;
    at(c, p + Offset(0, _squash * r * .3), k * (1 + .22 * _squash - .08 * speed), () => ball(c, Offset.zero, r, col, shadow: false), scaleY: k * tall);
  }
}

void _thumb(Canvas c, Size s) {
  flatArt = false; // This picture is the game itself, shading included.
  TowerGame().still(c, s);
}
