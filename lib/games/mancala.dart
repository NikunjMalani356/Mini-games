import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/mancala.dart';
import 'versus.dart';

const mancalaDef = GameDef(
  id: 'mancala',
  title: 'Mancala',
  shelf: Shelf.versus,
  color: Color(0xFF2C7D8C),
  goal: 'Collect more stones than your rival',
  howTo: [
    'Tap one of your pits on the right side. Its stones are dropped one by one around the board.',
    'End in your own store at the bottom and you play again.',
    'End in an empty pit of yours and you catch the stones across from it.',
  ],
  create: MancalaGame.new,
  thumb: _thumb,
  twoPlayers: true,
);

class _S {
  _S(this.pit, this.color);
  int pit;
  final Color color;
  Offset p = Offset.zero, from = Offset.zero, to = Offset.zero;
  double t = 1, delay = 0;
}

class MancalaGame extends MiniGame with Versus {
  late Mancala z;
  final _st = <_S>[];
  late Rect board;
  late List<Offset> _c;
  late double _r;
  int _press = -1;
  double _pressAt = -9;

  @override
  Color get bg => const Color(0xFF1F5F6B);
  @override
  int scoreOf(int side) => _st.where((s) => s.pit == Mancala.store(side - 1) && s.t >= 1).length;

  @override
  void start() {
    z = Mancala(!twoPlayers && spec.t < .2 ? 3 : 4);
    const cols = [Pal.coral, Pal.sky, Pal.sun, Pal.green, Pal.violet, Pal.pink];
    for (var i = 0; i < 14; i++) {
      for (var k = 0; k < z.p[i]; k++) _st.add(_S(i, cols[rng.nextInt(6)]));
    }
  }

  @override
  void layout() {
    final h = size.height - 56, w = min(size.width - 60, h * .46);
    board = Rect.fromCenter(center: Offset(size.width / 2, 48 + h / 2), width: w, height: min(h - 6, w * 2.35));
    final row = board.height / 8;
    _r = min(row * .43, w * .2);
    // The board stands upright: player pits run up the right side.
    _c = [
      for (var i = 0; i < 6; i++) Offset(board.center.dx + w * .235, board.bottom - row * (6.5 - i)),
      Offset(board.center.dx, board.bottom - row * .56),
      for (var i = 0; i < 6; i++) Offset(board.center.dx - w * .235, board.top + row * (6.5 - i)),
      Offset(board.center.dx, board.top + row * .56),
    ];
    _settle(jump: true);
  }

  /// Gives each stone a place inside its pit.
  void _settle({bool jump = false}) {
    final n = <int, int>{};
    for (final s in _st) {
      final k = n[s.pit] = (n[s.pit] ?? 0) + 1;
      final store = s.pit == 6 || s.pit == 13;
      final a = k * 2.4, d = _r * (store ? .16 * sqrt(k) : min(.62, .24 * sqrt(k - 1.0)));
      s.to = _c[s.pit] + Offset(cos(a) * d * (store ? 2.1 : 1), sin(a) * d * (store ? .8 : 1));
      if (jump) {
        s.p = s.to;
        s.t = 1;
      }
    }
  }

  @override
  List<Chip2> chips() => versusChips();

  @override
  void onDown(Offset p) {
    if (!canTouch) return;
    for (final i in z.moves(turn - 1)) {
      if ((_c[i] - p).distance < _r * 1.25) return _play(i);
    }
    sfx(Sfx.wrong, volume: .3);
  }

  void _play(int i) {
    busy = true;
    _press = i;
    _pressAt = time;
    final hand = _st.where((s) => s.pit == i).toList(), way = z.path(i);
    for (final (k, s) in hand.indexed) {
      s
        ..pit = way[k]
        ..from = s.p
        ..t = 0
        ..delay = k * .15;
      after(k * .15 + .3, () {
        sfx(Sfx.merge(min(9, k)), volume: .8);
        buzz();
        refresh();
      });
    }
    _settle();
    sfx(Sfx.pop);
    final side = turn;
    final (next, cap) = z.play(i);
    after(hand.length * .15 + .4, () {
      var wait = .1;
      if (cap >= 0) {
        wait = .7;
        final across = 12 - cap;
        for (final (k, s) in _st.where((s) => s.pit == cap || s.pit == across).toList().indexed) {
          s
            ..pit = Mancala.store(side - 1)
            ..from = s.p
            ..t = 0
            ..delay = k * .05;
        }
        _settle();
        sfx(Sfx.combo);
        buzz(2);
        fx.burst(_c[cap], Pal.sun, stars: true, n: 14);
        fx.say('Catch!', _c[cap], Pal.sun);
      }
      if (z.over) {
        after(wait, _sweep);
        return;
      }
      if (next == side - 1) fx.say('Again!', _c[Mancala.store(side - 1)], Colors.white);
      after(wait, () {
        busy = false;
        passTo(next + 1);
      });
      refresh();
    });
    refresh();
  }

  void _sweep() {
    z.sweep();
    for (final (k, s) in _st.where((s) => s.pit != 6 && s.pit != 13).toList().indexed) {
      s
        ..pit = s.pit < 6 ? 6 : 13
        ..from = s.p
        ..t = 0
        ..delay = k * .06;
    }
    _settle();
    sfx(Sfx.whoosh);
    final a = z.p[6], b = z.p[13];
    after(1.6, () => finishMatch(a, b, stars: a - b > 12 ? 3 : (a - b > 5 ? 2 : 1)));
  }

  @override
  void botMove() => _play(z.think(1, spec.t, rng));

  @override
  bool hint() {
    if (!canTouch) return false;
    _play(z.think(turn - 1, 1, rng));
    return true;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void update(double dt) {
    for (final s in _st) {
      if (s.t >= 1) {
        s.p = approachO(s.p, s.to, dt, 10);
      } else if (s.delay > 0) {
        s.delay -= dt;
      } else {
        s.t = min(1, s.t + dt / .32);
        s.p = Offset.lerp(s.from, s.to, easeInOut(s.t))! - Offset(0, sin(s.t * pi) * _r * .9);
      }
    }
  }

  @override
  void paint(Canvas c) {
    banner(c, Offset(size.width / 2, max(22, board.top - 26)));
    final k = appear(0, dur: .5);
    if (k <= 0) return;
    at(c, board.center, k, () {
      final b = board.shift(-board.center), rad = board.width * .24;
      rr(c, b.translate(0, 8), rad, const Color(0xFF5C3419));
      rr(c, b, rad, const Color(0xFFC98A4B));
      rr(c, b.deflate(7), rad * .85, const Color(0xFFDDA263));
    });
    final on = canTouch ? z.moves(turn - 1).toSet() : <int>{};
    for (var i = 0; i < 14; i++) {
      final a = appear(i, step: .04);
      if (a <= 0) continue;
      final store = i == 6 || i == 13;
      at(c, _c[i], a * (i == _press && time - _pressAt < .2 ? .93 : 1), () {
        final r = store
            ? Rect.fromCenter(center: Offset.zero, width: board.width * .8, height: _r * 1.75)
            : Rect.fromCircle(center: Offset.zero, radius: _r);
        final col = store ? (i == 6 ? p1Color : p2Color) : const Color(0xFF8C5427);
        if (on.contains(i)) rr(c, r.inflate(4 + sin(time * 5) * 1), _r * 2, alpha(turn == 1 ? p1Color : p2Color, .9));
        rr(c, r, _r, store ? shade(col, -.35) : const Color(0xFF7A4720));
        rr(c, Rect.fromLTRB(r.left + 2, r.top + 6, r.right - 2, r.bottom), _r, store ? shade(col, -.15) : col);
      });
    }
    if (on.isNotEmpty) wake(.3);
    for (final s in _st) {
      final e = time > 3 ? 1.0 : backOut((time - .5 - s.pit * .035) / .3);
      if (e > 0) ball(c, s.p, _r * .23 * e, s.color);
    }
    if (time < 1) return;
    for (var i = 0; i < 14; i++) {
      final n = _st.where((s) => s.pit == i && s.t >= 1).length;
      final side = i == 6 || i == 13;
      final p = side ? _c[i] + Offset(board.width * .32, 0) : _c[i] + Offset((i < 6 ? 1 : -1) * (_r + 21), 0);
      if (!side) c.drawCircle(p, 13, fill(alpha(i < 6 ? p1Color : p2Color, .9)));
      text(c, '$n', p, side ? 24 : 15, Colors.white);
    }
  }
}

void _thumb(Canvas c, Size s) {
  final b = Rect.fromCenter(center: s.center(Offset.zero), width: s.width * .84, height: s.height * .52);
  c.save();
  c.translate(b.center.dx, b.center.dy);
  c.rotate(-.12);
  c.translate(-b.center.dx, -b.center.dy);
  rr(c, b.translate(0, 6), 26, const Color(0xFF5C3419));
  rr(c, b, 26, const Color(0xFFDDA263));
  final r = b.width * .075;
  final rnd = Random(3);
  for (final x in [.09, .91]) {
    rr(c, Rect.fromCenter(center: Offset(b.left + b.width * x, b.center.dy), width: r * 1.7, height: b.height * .72), r, const Color(0xFF8C5427));
  }
  for (var i = 0; i < 10; i++) {
    final p = Offset(b.left + b.width * (.25 + i % 5 * .125), b.top + b.height * (i < 5 ? .29 : .71));
    c.drawCircle(p, r, fill(const Color(0xFF8C5427)));
    for (var k = 0; k < 1 + i % 4; k++) ball(c, p + Offset.fromDirection(k * 2.1, r * .42), r * .33, Pal.pieces[rnd.nextInt(6)], shadow: false);
  }
  c.restore();
}
