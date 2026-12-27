import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/checkers.dart';
import 'versus.dart';

const checkersDef = GameDef(
  id: 'checkers',
  title: 'Checkers',
  color: Color(0xFF8C5A6B),
  card: Color(0xFF7E535D),
  ink: Color(0xFFEDDBC3),
  goal: 'Take every piece of your rival',
  howTo: [
    'Move one step diagonally forward. Tap a piece, then tap where it should go.',
    'Jump over a rival piece to take it. If you can jump, you have to.',
    'Reach the far side and your piece becomes a king that also moves back.',
  ],
  create: CheckersGame.new,
  thumb: _thumb,
  twoPlayers: true,
);

class CheckersGame extends MiniGame with Versus {
  var z = Checkers();
  late Grid g;
  List<CMove> _moves = const [];
  int _sel = -1, _quiet = 0;
  CMove? _anim;
  double _animT = 0;
  int _animV = 0;
  final _dying = <int, (int, double)>{};
  final _saved = <(List<int>, int)>[];

  @override
  Color get bg => const Color(0xFF6B4453);
  @override
  int scoreOf(int side) => side == 1 ? _rivals - z.count(-1) : 12 - z.count(1);
  int _rivals = 12;
  int _sgn(int t) => t == 1 ? 1 : -1;

  @override
  void start() {
    // Gentle levels start with fewer rivals.
    if (!twoPlayers && spec.t < .22) {
      final drop = spec.t < .1 ? 4 : 2;
      final b = [...z.b];
      for (var i = 0, n = 0; n < drop; i++) {
        if (b[i] == -1) {
          b[i] = 0;
          n++;
        }
      }
      z = Checkers.from(b);
      _rivals = z.count(-1);
    }
    _moves = z.moves(1);
  }

  @override
  void layout() => g = Grid.fit(size, 8, 8, pad: 16, top: 50);

  @override
  List<Chip2> chips() => versusChips();

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    if (i < 0 || !canTouch || _anim != null) return;
    final m = _sel < 0 ? null : _moves.where((m) => m.path.first == _sel && (m.path.last == i || (m.path.length > 1 && m.path[1] == i))).firstOrNull;
    if (m != null) return _go(m);
    if (z.b[i].sign == _sgn(turn)) {
      if (_moves.any((m) => m.path.first == i)) {
        _sel = i;
        sfx(Sfx.select);
      } else {
        sfx(Sfx.wrong, volume: .5);
        if (_moves.isNotEmpty && _moves.first.taken.isNotEmpty) host.toast('You have to jump');
      }
    } else {
      _sel = -1;
    }
    buzz();
  }

  void _go(CMove m) {
    if (turn == 1 || twoPlayers) _saved.add(([...z.b], turn));
    _dying.clear();
    _anim = m;
    _animT = 0;
    _animV = z.b[m.path.first];
    _sel = -1;
    sfx(Sfx.slide, volume: .6);
    wake(m.path.length * .3 + 1);
  }

  void _end() {
    final m = _anim!;
    final was = _animV;
    z = z.play(m);
    _anim = null;
    _quiet = m.taken.isEmpty && was.abs() == 2 ? _quiet + 1 : 0;
    if (z.b[m.path.last] != was) {
      sfx(Sfx.star);
      fx.burst(g.ofIndex(m.path.last).center, Pal.sun, stars: true);
      fx.say('King!', g.ofIndex(m.path.last).center, Pal.sun);
    }
    sfx(Sfx.place);
    buzz(1);
    final next = 3 - turn;
    _moves = z.moves(_sgn(next));
    if (_moves.isEmpty) {
      final w = turn;
      turn = next;
      after(.5, () => finishMatch(w == 1 ? 1 : 0, w == 1 ? 0 : 1,
          stars: z.count(1) > 6 ? 3 : (z.count(1) > 3 ? 2 : 1), note: w == 1 ? '${z.count(1)} pieces left' : 'No moves left'));
    } else if (_quiet > 40) {
      host.draw('Nobody can break through');
    } else {
      passTo(next);
    }
  }

  @override
  void botMove() => _go(z.think(-1, spec.t, rng));

  @override
  bool hint() {
    if (!canTouch || _anim != null) return false;
    _go(z.think(_sgn(turn), 1, rng));
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_saved.isEmpty || !canTouch || _anim != null) return;
          final (b, t) = _saved.removeLast();
          z = Checkers.from(b);
          turn = t;
          _sel = -1;
          _moves = z.moves(_sgn(t));
          sfx(Sfx.undo);
          refresh();
          wake();
        }, enabled: _saved.isNotEmpty),
        hintTool(),
      ];

  @override
  void update(double dt) {
    final m = _anim;
    if (m == null) return;
    final before = _animT.floor();
    _animT += dt / .27;
    if (_animT.floor() > before && m.taken.length > before) {
      final t = m.taken[before];
      _dying[t] = (z.b[t], time);
      sfx(Sfx.hit);
      buzz(1);
      fx.burst(g.ofIndex(t).center, z.b[t] > 0 ? p1Color : p2Color, n: 10);
      refresh();
    }
    if (_animT >= m.path.length - 1) {
      _end();
    }
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    banner(c, Offset(size.width / 2, max(26, g.rect.top - 38)));
    final k0 = appear(0);
    if (k0 > 0) {
      at(c, g.rect.center, k0, () {
        final r = g.rect.shift(-g.rect.center);
        rr(c, r.inflate(9).translate(0, 5), 14, const Color(0xFF3B2029));
        rr(c, r.inflate(9), 14, const Color(0xFF4F2C38));
      });
    }
    final can = {if (canTouch && _anim == null) for (final m in _moves) m.path.first};
    for (var i = 0; i < 64; i++) {
      final k = appear(i % 8 + i ~/ 8, step: .025);
      if (k > 0) {
        at(c, g.ofIndex(i).center, k, () => c.drawRect(Rect.fromCenter(center: Offset.zero, width: cell + .5, height: cell + .5), fill((i % 8 + i ~/ 8).isEven ? const Color(0xFFF1D9B8) : const Color(0xFFB07A5B))));
      }
    }
    if (_sel >= 0) {
      for (final m in _moves.where((m) => m.path.first == _sel)) {
        for (final (j, p) in m.path.skip(1).indexed) {
          c.drawCircle(g.ofIndex(p).center, cell * (j == m.path.length - 2 ? .2 : .1) * (1 + .1 * sin(time * 6)), fill(alpha(Pal.sun, .95)));
        }
      }
      wake(.3);
    }
    for (var i = 0; i < 64; i++) {
      final v = z.b[i];
      if (v == 0 || (_anim != null && (_anim!.path.first == i || _dying.containsKey(i)))) continue;
      final e = time > 3 ? 1.0 : easeOut((time - .4 - (v > 0 ? 63 - i : i) * .016) / .35);
      if (e <= 0) continue;
      final lift = i == _sel ? cell * .1 : 0.0;
      _man(c, g.ofIndex(i).center - Offset(0, lift + (1 - e) * 150 * v.sign * -1), cell * .4, v, glow: can.contains(i) && (_moves.first.taken.isNotEmpty || i == _sel));
    }
    for (final e in _dying.entries) {
      final a = (time - e.value.$2) / .25;
      if (a < 1) at(c, g.ofIndex(e.key).center, 1 + a * .4, () => _man(c, Offset.zero, cell * .4 * (1 - a), e.value.$1));
    }
    if (_anim != null) {
      final s = min(_animT.floor(), _anim!.path.length - 2), f = easeInOut(_animT - s);
      final p = Offset.lerp(g.ofIndex(_anim!.path[s]).center, g.ofIndex(_anim!.path[s + 1]).center, f)!;
      _man(c, p - Offset(0, sin(f * pi) * cell * (_anim!.taken.isEmpty ? .12 : .45)), cell * .43, _animV);
    }
  }
}

void _man(Canvas c, Offset p, double r, int v, {bool glow = false}) {
  if (r <= 0) return;
  final col = v > 0 ? p1Color : p2Color;
  if (glow) c.drawCircle(p, r * 1.16, fill(Pal.sun));
  if (flatArt) {
    c.drawCircle(p, r, fill(const Color(0xFF101114)));
    c.drawCircle(p, r * .84, fill(v > 0 ? Colors.white : Pal.slate));
    if (v.abs() == 2) crown(c, p, r * .46, Pal.amber);
    return;
  }
  c.drawCircle(p + Offset(0, r * .2), r, fill(alpha(Pal.ink, .4)));
  c.drawCircle(p + Offset(0, r * .1), r, fill(shade(col, -.45)));
  c.drawCircle(p, r, fill(col));
  c.drawCircle(p, r * .74, stroke(shade(col, -.2), r * .1));
  c.drawArc(Rect.fromCircle(center: p, radius: r * .88), -2.6, 1.3, false, stroke(alpha(Colors.white, .5), r * .1));
  if (v.abs() == 2) crown(c, p, r * .52, Pal.sun);
}

void crown(Canvas c, Offset p, double r, Color col) => c.drawPath(
    polygon([
      p + Offset(-r, r * .6), p + Offset(-r, -r * .5), p + Offset(-r * .45, 0), p + Offset(0, -r * .85), //
      p + Offset(r * .45, 0), p + Offset(r, -r * .5), p + Offset(r, r * .6),
    ]),
    fill(col));

void _thumb(Canvas c, Size s) {
  final u = s.width * .26;
  c.save();
  c.translate(s.width * .45, s.height * .2);
  c.rotate(.26);
  for (var y = 0; y < 5; y++) {
    for (var x = -3; x < 4; x++) {
      c.drawRect(Rect.fromLTWH(x * u, y * u, u + .5, u + .5), fill((x + y).isEven ? const Color(0xFFEBDCC5) : const Color(0xFFB59877)));
    }
  }
  c.drawLine(Offset(-3 * u, 0), Offset(4 * u, 0), stroke(const Color(0xFF101114), u * .08));
  for (final (x, y, v) in [(0, 1, -1), (-2, 1, -1), (1, 0, -1), (1, 2, 1), (0, 3, 1), (-1, 2, 2)]) _man(c, Offset((x + .5) * u, (y + .5) * u), u * .39, v);
  c.restore();
}
