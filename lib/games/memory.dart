import 'dart:math';
import 'package:flutter/material.dart';
import '../core/art.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const memoryDef = GameDef(
  id: 'memory',
  title: 'Memory',
  color: Color(0xFFFFA62B),
  card: Color(0xFF4E343F),
  ink: Color(0xFFFEBA31),
  goal: 'Find all matching pairs',
  howTo: [
    'Take a good look while the cards are open at the start.',
    'Turn over two cards. If they match, they stay open.',
    'You have a limited number of misses, so try to remember every card.',
  ],
  create: MemoryGame.new,
  thumb: _thumb,
);

class MemoryGame extends MiniGame {
  late int cols, rows;
  late List<int> card;
  late List<bool> open, found;
  late List<double> flip, foundAt;
  late Grid g;
  final _pick = <int>[];
  final _seen = <int>{};
  int _miss = 0, _allowed = 0, _streak = 0;
  double _peek = 0;
  bool _busy = true;

  @override
  Color get bg => const Color(0xFF4A3B8F);
  @override
  double get introLength => _peek + .9;

  @override
  void start() {
    const sizes = [(2, 3), (3, 4), (4, 4), (4, 5), (4, 6), (5, 6), (5, 6), (6, 6), (6, 7), (6, 8)];
    final dim = sizes[(spec.t * 9.6).floor().clamp(0, 9)];
    cols = dim.$1;
    rows = dim.$2;
    final n = cols * rows;
    final kinds = List.generate(26, (i) => i)..shuffle(rng);
    card = [for (var i = 0; i < n ~/ 2; i++) ...[kinds[i], kinds[i]]]..shuffle(rng);
    open = List.filled(n, false);
    found = List.filled(n, false);
    flip = List.filled(n, 0);
    foundAt = List.filled(n, -9);
    _allowed = max(4, (n * (1.15 - spec.t * .45)).round());
    _peek = 1.0 + n * .07 * (1.2 - spec.t * .7);
    after(.9, () {
      open.fillRange(0, n, true);
      sfx(Sfx.whoosh);
    });
    after(.9 + _peek, () {
      open.fillRange(0, n, false);
      sfx(Sfx.flip);
      _busy = false;
    });
  }

  @override
  void layout() => g = Grid.fit(size, cols, rows, pad: 14, maxCell: 104);

  @override
  List<Chip2> chips() => [
        Chip2('Pairs', '${found.where((f) => f).length ~/ 2} / ${card.length ~/ 2}', color: Pal.sun),
        Chip2('Misses left', '${_allowed - _miss}', color: _allowed - _miss < 4 ? Pal.coral : null),
      ];

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    if (i < 0 || _busy || open[i] || found[i]) return;
    _turn(i);
  }

  void _turn(int i) {
    open[i] = true;
    _pick.add(i);
    sfx(Sfx.flip);
    buzz();
    if (_pick.length < 2) return;
    _busy = true;
    final [a, b] = _pick;
    _pick.clear();
    final known = _seen.contains(a) || _seen.contains(b) || [for (final s in _seen) card[s]].contains(card[a]);
    _seen.addAll([a, b]);
    if (card[a] == card[b]) {
      after(.38, () {
        found[a] = found[b] = true;
        foundAt[a] = foundAt[b] = time;
        _busy = false;
        _streak++;
        sfx(Sfx.merge(min(9, 2 + _streak)));
        buzz(1);
        for (final k in [a, b]) fx.burst(g.ofIndex(k).center, Pal.sun, stars: true, n: 9);
        if (_streak > 1) fx.say('$_streak in a row!', Offset(size.width / 2, g.rect.top + 10), Pal.sun, size: 24);
        refresh();
        if (found.every((f) => f)) {
          final k = _miss / _allowed;
          after(.4, () => win(stars: k < .4 ? 3 : (k < .75 ? 2 : 1), note: _miss == 0 ? 'Not a single miss!' : '$_miss misses'));
        }
      });
    } else {
      _streak = 0;
      if (known) _miss++; // Turning unknown cards is free.
      after(.75, () {
        open[a] = open[b] = false;
        _busy = false;
        sfx(Sfx.flip, volume: .6);
        refresh();
        if (_miss >= _allowed) lose('Out of misses');
      });
    }
    refresh();
  }

  @override
  bool hint() {
    if (_busy || !found.contains(false)) return false;
    final a = _pick.isNotEmpty ? _pick.first : [for (var i = 0; i < card.length; i++) if (!found[i]) i].first;
    for (var b = 0; b < card.length; b++) {
      if (b == a || card[b] != card[a]) continue;
      if (_pick.isEmpty) _turn(a);
      _turn(b);
      return true;
    }
    return false;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void update(double dt) {
    for (var i = 0; i < card.length; i++) flip[i] = approach(flip[i], open[i] || found[i] ? 1 : 0, dt, 13);
  }

  @override
  void paint(Canvas c) {
    final w = g.cell - 8;
    for (var i = 0; i < card.length; i++) {
      final e = time > 3 ? 1.0 : easeOut((time - .08 - i * .022) / .4);
      if (e <= 0) continue;
      // Cards are dealt from the bottom of the screen.
      final p = Offset.lerp(Offset(size.width / 2, size.height + 80), g.ofIndex(i).center, e)!;
      final f = flip[i], sx = cos(f * pi).abs();
      final since = time - foundAt[i];
      final hop = since < .5 ? sin(since / .5 * pi) * .14 : 0.0;
      at(c, p, 1 + hop, () {
        c.scale(max(.03, sx), 1);
        final r = Rect.fromCenter(center: Offset.zero, width: w, height: w);
        if (f < .5) {
          tile(c, r, w * .2, Pal.sun, depth: .07, shine: false);
          c.drawPath(starPath(Offset(0, -w * .03), w * .23), fill(alpha(Colors.white, .75)));
        } else {
          tile(c, r, w * .2, found[i] ? const Color(0xFFD5F7E9) : Colors.white, depth: .07, shine: false);
          _face(c, Offset(0, -w * .02), w * .3, card[i]);
        }
      }, angle: (1 - e) * 2);
    }
  }
}

void _face(Canvas c, Offset p, double r, int k) => k < 10 ? pet(c, p, r, k) : fruit(c, p, r, k - 10);

void _thumb(Canvas c, Size s) {
  final u = s.width * .27;
  for (var i = 0; i < 9; i++) {
    final p = Offset(s.width / 2 + (i % 3 - 1) * u * 1.08, s.height / 2 + (i ~/ 3 - 1) * u * 1.08);
    final up = i == 1 || i == 3 || i == 8;
    tile(c, Rect.fromCenter(center: p, width: u, height: u), u * .22, up ? Colors.white : Pal.amber, depth: .08, shine: false);
    if (up) {
      _face(c, p - Offset(0, u * .03), u * .3, i == 3 ? 14 : 6);
    } else {
      c.drawPath(starPath(p, u * .22), fill(alpha(Colors.white, .5)));
    }
  }
}
