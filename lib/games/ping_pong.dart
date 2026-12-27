import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const pongDef = GameDef(
  id: 'pingpong',
  title: 'Ping Pong',
  color: Color(0xFFFFB02E),
  card: Color(0xFFFFBE30),
  ink: Color(0xFF424953),
  goal: 'Win the rally against the bot',
  howTo: [
    'Slide your finger to move your bat.',
    'Hit the ball with the side of the bat, or while moving, to send it into a corner.',
    'The ball gets faster in long rallies. First to reach the points wins.',
  ],
  create: PongGame.new,
  thumb: _thumb,
);

class PongGame extends MiniGame {
  late Rect tb;
  late double pr; // bat radius
  late Offset me, bot, ball0;
  Offset _want = Offset.zero, _v = Offset.zero;
  double _meV = 0, _z = 0, _from = 0, _to = 1, _speed = 0, _serveAt = 0, _err = 0, _swingMe = -9, _swingBot = -9;
  int mine = 0, his = 0, _rally = 0, _goal = 5;
  bool _live = false, _bounced = false, _iServe = true;
  final _trail = <(Offset, double)>[];

  @override
  Color get bg => const Color(0xFFF29F05);
  @override
  bool get darkBg => false;
  @override
  bool get realtime => true;

  @override
  void start() => _goal = spec.t < .25 ? 3 : (spec.t < .6 ? 5 : 7);

  @override
  void layout() {
    final h = size.height - 60, w = min(size.width - 56, h * .62);
    tb = Rect.fromCenter(center: mid, width: w, height: min(h - 40, w * 1.72));
    pr = tb.width * .115;
    me = _want = Offset(mid.dx, tb.bottom - 4);
    bot = Offset(mid.dx, tb.top + 4);
    ball0 = me - Offset(0, pr * 1.3);
    _serveAt = time + 1.6;
  }

  @override
  bool get versus => true;

  @override
  List<Chip2> chips() => [
        Chip2('You', '$mine', color: Pal.coral, active: _live && _v.dy > 0),
        Chip2('First to', '$_goal'),
        Chip2('Bot', '$his', color: Pal.sky, active: _live && _v.dy < 0),
      ];

  @override
  void onDown(Offset p) => _want = p - Offset(0, pr * .9);
  @override
  void onMove(Offset p) => _want = p - Offset(0, pr * .9);

  void _launch(Offset from, double toY, double targetX) {
    final t = (toY - from.dy).abs() / _speed;
    _v = Offset((targetX - from.dx) / t, (toY - from.dy) / t);
    _from = from.dy;
    _to = toY;
    _bounced = false;
  }

  double _clampX(double x) => x.clamp(tb.left + 10, tb.right - 10).toDouble();

  void _hitByMe() {
    _rally++;
    _speed *= 1.035;
    final off = ((ball0.dx - me.dx) / pr).clamp(-1.0, 1.0);
    _launch(ball0, tb.top - 6, _clampX(mid.dx + off * tb.width * .42 + _meV * .1));
    _swingMe = time;
    _err = (rng.nextDouble() * 2 - 1) * pr * spec.lerp(2.5, .8);
    sfx(Sfx.hit);
    buzz(1);
    fx.burst(ball0, Colors.white, n: 6, speed: 130, size: 3);
    refresh();
  }

  void _hitByBot() {
    _rally++;
    _speed *= 1.035;
    // Better bots aim away from the player.
    final corner = me.dx > mid.dx ? tb.left + tb.width * .12 : tb.right - tb.width * .12;
    final any = tb.left + tb.width * (.15 + rng.nextDouble() * .7);
    _launch(ball0, tb.bottom + 6, _clampX(any + (corner - any) * spec.t * (.4 + rng.nextDouble() * .6)));
    _swingBot = time;
    sfx(Sfx.hit, volume: .8);
    fx.burst(ball0, Colors.white, n: 5, speed: 110, size: 3);
    refresh();
  }

  void _point(bool toMe) {
    _live = false;
    toMe ? mine++ : his++;
    fx.say(toMe ? 'Point!' : 'Bot scores', mid, toMe ? Colors.white : Pal.ink, size: 36);
    if (_rally > 5) fx.say('Rally $_rally', mid + const Offset(0, 40), Pal.sun, size: 24);
    sfx(toMe ? Sfx.star : Sfx.undo);
    buzz(2);
    _iServe = !toMe;
    _serveAt = time + 1.3;
    _rally = 0;
    refresh();
    if (mine >= _goal || his >= _goal) {
      final d = mine - his;
      after(.5, () => mine >= _goal ? win(stars: d >= _goal - 1 ? 3 : (d > 1 ? 2 : 1), note: '$mine to $his') : lose('$mine to $his'));
    }
  }

  @override
  void update(double dt) {
    final x0 = me.dx;
    final w = Offset(_want.dx.clamp(tb.left - pr * .4, tb.right + pr * .4), _want.dy.clamp(tb.bottom - tb.height * .2, tb.bottom + pr * .6));
    me = approachO(me, w, dt, 30);
    _meV = approach(_meV, (me.dx - x0) / max(dt, .001), dt, 20);
    if (over || time < 1) return;
    if (!_live) {
      final s = _iServe ? me - Offset(0, pr * 1.1) : bot + Offset(0, pr * 1.1);
      ball0 = approachO(ball0, s, dt, 14);
      _z = 0;
      bot = approachO(bot, Offset(mid.dx + sin(time * 2) * tb.width * .1, tb.top + 4), dt, 4);
      if (time > _serveAt && mine < _goal && his < _goal) {
        _speed = tb.height * spec.lerp(.8, 1.28);
        _live = true;
        _iServe ? _hitByMe() : _hitByBot();
      }
      return;
    }
    ball0 += _v * dt;
    _trail.add((ball0, time));
    _trail.removeWhere((t) => time - t.$2 > .13);
    final f = clamp01((ball0.dy - _from) / (_to - _from));
    _z = f < .72 ? sin(f / .72 * pi) : sin((f - .72) / .28 * pi * .75) * .55;
    if (f >= .72 && !_bounced) {
      _bounced = true;
      sfx(Sfx.bounce, volume: .5);
      fx.ring(ball0, alpha(Colors.white, .8), size: pr * .7);
    }
    // Bot runs towards where the ball will arrive.
    final speed = tb.width * spec.lerp(.3, 1.2);
    final goal = _v.dy < 0 ? ball0.dx + _v.dx * ((tb.top + 4 - ball0.dy) / _v.dy) + _err : mid.dx + (ball0.dx - mid.dx) * .25;
    bot = Offset(bot.dx + (goal - bot.dx).clamp(-speed * dt, speed * dt), tb.top + 4 + sin(clamp01((time - _swingBot) / .2) * pi) * 12);
    final br = pr * .32;
    if (_v.dy < 0 && ball0.dy <= bot.dy + pr * .5) {
      if ((ball0.dx - bot.dx).abs() < pr + br) {
        _hitByBot();
      } else if (ball0.dy < tb.top - 40) {
        _point(true);
      }
    } else if (_v.dy > 0 && _bounced) {
      if (ball0.dy >= me.dy - pr * .6 && ball0.dy < me.dy + pr && (ball0.dx - me.dx).abs() < pr + br) {
        _hitByMe();
      } else if (ball0.dy > tb.bottom + 46) {
        _point(false);
      }
    }
  }

  @override
  bool hint() {
    if (!_live || _v.dy < 0) return true;
    final x = ball0.dx + _v.dx * ((tb.bottom - 4 - ball0.dy) / _v.dy);
    _want = Offset(x + (bot.dx > mid.dx ? pr * .7 : -pr * .7), tb.bottom - 4);
    return true;
  }

  @override
  void paint(Canvas c) {
    final k = appear(0, dur: .6);
    if (k <= 0) return;
    at(c, tb.center, k, () {
      final t = tb.shift(-tb.center);
      rr(c, t.inflate(8).translate(0, 10), 16, alpha(Pal.ink, .25));
      rr(c, t.inflate(8), 16, Pal.ink);
      rr(c, t, 9, const Color(0xFF2E9E5B));
      c.drawRect(Rect.fromLTRB(t.left, t.top, t.right, 0), fill(const Color(0xFF35AD65)));
      rrStroke(c, t.deflate(4), 6, Colors.white, 4);
      c.drawLine(Offset(0, t.top + 6), Offset(0, t.bottom - 6), stroke(alpha(Colors.white, .6), 3));
      c.drawLine(Offset(t.left - 14, 0), Offset(t.right + 14, 0), stroke(Pal.ink, 8));
      c.drawLine(Offset(t.left - 14, -2), Offset(t.right + 14, -2), stroke(Colors.white, 3));
    });
    if (time < .5) return;
    final sway = sin(clamp01((time - _swingMe) / .2) * pi);
    _bat(c, bot, pr, Pal.sky, up: false);
    final br = pr * .32;
    if (time > .9) {
      for (final (i, (p, _)) in _trail.indexed) {
        c.drawCircle(p - Offset(0, _z * tb.height * .06), br * (i + 1) / _trail.length, fill(alpha(Colors.white, .16)));
      }
      c.drawOval(Rect.fromCenter(center: ball0 + Offset(br * .5, br * .8), width: br * 2, height: br * 1.4), fill(alpha(Pal.ink, .28)));
    }
    _bat(c, me - Offset(0, sway * 14), pr, Pal.coral, up: true);
    if (time > .9) {
      final p = ball0 - Offset(0, _z * tb.height * .06);
      c.drawCircle(p, br * (1 + _z * .35), fill(Pal.ink));
      c.drawCircle(p, br * (1 + _z * .35) - 2.6, fill(Colors.white));
    }
  }
}

void _bat(Canvas c, Offset p, double r, Color col, {required bool up}) {
  final d = up ? 1.0 : -1.0;
  if (!flatArt) c.drawOval(Rect.fromCenter(center: p + Offset(5, 9), width: r * 2.1, height: r * 1.9), fill(alpha(Pal.ink, .22)));
  c.drawLine(p + Offset(0, d * r * .7), p + Offset(0, d * r * 1.6), stroke(Pal.ink, r * .52));
  c.drawLine(p + Offset(0, d * r * .8), p + Offset(0, d * r * 1.58), stroke(const Color(0xFFE0A066), r * .3));
  c.drawOval(Rect.fromCenter(center: p, width: r * 2.1, height: r * 1.95), fill(Pal.ink));
  c.drawOval(Rect.fromCenter(center: p, width: r * 1.84, height: r * 1.7), fill(col));
  if (!flatArt) c.drawOval(Rect.fromCenter(center: p + Offset(-r * .25, -r * .3), width: r * .8, height: r * .5), fill(alpha(Colors.white, .25)));
}

void _thumb(Canvas c, Size s) {
  final w = s.width;
  c.save();
  c.translate(w * .5, s.height * .5);
  c.rotate(.5);
  final t = Rect.fromCenter(center: Offset.zero, width: w * .52, height: w * .84);
  rr(c, t.inflate(5), 10, Pal.ink);
  rr(c, t, 6, const Color(0xFF2E9E5B));
  rrStroke(c, t.deflate(4), 4, Colors.white, 3);
  c.drawLine(Offset(t.left - 6, 0), Offset(t.right + 6, 0), stroke(Colors.white, 4));
  _bat(c, Offset(-w * .1, w * .38), w * .12, Pal.coral, up: true);
  _bat(c, Offset(w * .12, -w * .38), w * .12, Pal.sky, up: false);
  c.drawCircle(Offset(w * .03, w * .06), w * .05, fill(Pal.ink));
  c.drawCircle(Offset(w * .03, w * .06), w * .037, fill(Colors.white));
  c.restore();
}
