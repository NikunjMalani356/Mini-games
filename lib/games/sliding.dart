import 'dart:math';
import 'package:flutter/material.dart';
import '../core/art.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const slidingDef = GameDef(
  id: 'sliding',
  title: 'Sliding Picture',
  color: Color(0xFF2F7F9E),
  card: Color(0xFF325771),
  ink: Color(0xFFFFFFFF),
  goal: 'Slide the tiles back into a picture',
  howTo: [
    'Tap a tile next to the gap and it slides over. Tap further away to push a whole line.',
    'Put the numbers in order from top left to bottom right.',
    'Hold the eye button to see the finished picture.',
  ],
  create: SlidingGame.new,
  thumb: _thumb,
);

class SlidingGame extends MiniGame {
  late int n;
  late List<int> at_; // tile at each cell; n*n-1 is the gap
  late List<Offset> pos; // animated cell position per tile
  late Grid g;
  final _path = <int>[]; // gap positions, newest last; walking it back solves the board
  int _moves = 0, _par = 0, _scene = 0;
  bool _peek = false;
  double _doneAt = 99;

  @override
  Color get bg => const Color(0xFF1F4E66);
  int get _gap => n * n - 1;

  @override
  void start() {
    n = spec.t < .3 ? 3 : (spec.t < .72 ? 4 : 5);
    _scene = rng.nextInt(4);
    at_ = List.generate(n * n, (i) => i);
    final steps = spec.lerpInt(14, 150) + rng.nextInt(6);
    var gap = _gap, last = -1;
    _path.add(gap);
    for (var i = 0; i < steps; i++) {
      final o = _around(gap).where((x) => x != last).toList();
      final to = o[rng.nextInt(o.length)];
      at_[gap] = at_[to];
      at_[to] = _gap;
      last = gap;
      gap = to;
      _walk(gap);
    }
    if (_solved) return start();
    _par = _path.length;
    pos = List.filled(n * n, Offset.zero);
    for (var i = 0; i < n * n; i++) pos[at_[i]] = Offset((i % n).toDouble(), (i ~/ n).toDouble());
  }

  /// Extends the way home, cutting out any loop.
  void _walk(int gap) {
    _path.add(gap);
    if (_path.length > 2 && _path[_path.length - 3] == gap) _path.length -= 2;
  }

  Iterable<int> _around(int i) sync* {
    if (i % n > 0) yield i - 1;
    if (i % n < n - 1) yield i + 1;
    if (i >= n) yield i - n;
    if (i < n * n - n) yield i + n;
  }

  bool get _solved => at_.indexed.every((e) => e.$1 == e.$2);

  @override
  void layout() => g = Grid.fit(size, n, n, pad: 24, maxCell: 118);

  @override
  List<Chip2> chips() => [Chip2('Moves', '$_moves'), Chip2('In place', '${at_.indexed.where((e) => e.$1 == e.$2 && e.$2 != _gap).length} / ${n * n - 1}', color: Pal.sun)];

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    if (i < 0 || _doneAt < 99) return;
    final gap = at_.indexOf(_gap);
    if (i == gap) return;
    if (i ~/ n != gap ~/ n && i % n != gap % n) {
      sfx(Sfx.wrong, volume: .4);
      return;
    }
    final step = i ~/ n == gap ~/ n ? (i > gap ? 1 : -1) : (i > gap ? n : -n);
    for (var k = gap; k != i; k += step) _shift(k, k + step);
    _after();
  }

  void _shift(int gap, int from) {
    at_[gap] = at_[from];
    at_[from] = _gap;
    _walk(from);
    _moves++;
  }

  void _after() {
    sfx(Sfx.slide);
    sfx(Sfx.place, volume: .5);
    buzz();
    refresh();
    if (_solved) {
      _doneAt = time;
      sfx(Sfx.combo);
      after(.9, () => win(stars: _moves <= _par * 1.3 ? 3 : (_moves <= _par * 3 ? 2 : 1), note: 'Finished in $_moves moves'));
    }
  }

  @override
  bool hint() {
    if (_path.length < 2 || _doneAt < 99) return false;
    final gap = at_.indexOf(_gap);
    _shift(gap, _path[_path.length - 2]);
    _after();
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.visibility_rounded, 'Picture', () {
          _peek = !_peek;
          refresh();
          wake();
        }, active: _peek),
        hintTool(),
      ];

  double _peekV = 0;

  @override
  void update(double dt) {
    _peekV = approach(_peekV, _peek ? 1 : 0, dt, 12);
    for (var i = 0; i < n * n; i++) {
      final t = at_[i];
      pos[t] = approachO(pos[t], Offset((i % n).toDouble(), (i ~/ n).toDouble()), dt, 24);
    }
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell, full = g.rect;
    final k0 = appear(0);
    if (k0 <= 0) return;
    at(c, full.center, k0, () {
      final f = full.shift(-full.center);
      rr(c, f.inflate(14).translate(0, 5), 26, const Color(0xFF0E2B3A));
      rr(c, f.inflate(14), 26, const Color(0xFF7C4F2C));
      rr(c, f.inflate(5), 14, const Color(0xFF3A2414));
    });
    final done = clamp01((time - _doneAt) * 3);
    for (var t = 0; t < n * n; t++) {
      if (t == _gap && done == 0) continue;
      final k = t == _gap ? backOut(done) : appear(t + 2, step: .04);
      if (k <= 0) continue;
      final p = g.center(pos[t].dx, pos[t].dy);
      final gap = 3.0 * (1 - done);
      at(c, p, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell - gap + .5, height: cell - gap + .5);
        c.save();
        c.clipRRect(RRect.fromRectAndRadius(b, Radius.circular(cell * .12 * (1 - done))));
        c.translate(-(t % n + .5) * cell, -(t ~/ n + .5) * cell);
        _paintScene(c, Size(cell * n, cell * n), _scene);
        c.restore();
        if (done < 1 && t != _gap) {
          rrStroke(c, b.deflate(1.5), cell * .11, alpha(Colors.white, .5 * (1 - done)), 2.5);
          final q = Offset(-cell * .3, -cell * .3);
          c.drawCircle(q, cell * .15, fill(alpha(Pal.ink, .72 * (1 - done))));
          text(c, '${t + 1}', q, cell * .18, alpha(Colors.white, 1 - done));
        }
      });
    }
    if (_peekV > 0) {
      c.saveLayer(full, Paint()..color = alpha(Colors.white, _peekV));
      c.translate(full.left, full.top);
      _paintScene(c, full.size, _scene);
      c.restore();
    }
  }
}

/// Four little pictures: hills, sea, night and garden.
void _paintScene(Canvas c, Size s, int k) {
  final w = s.width, h = s.height;
  void sky(Color a, Color b) => c.drawRect(
      Offset.zero & s,
      flatArt ? fill(a) : (Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a, b])
            .createShader(Offset.zero & s)));
  void hill(double y, double amp, double ph, Color col) {
    final p = Path()..moveTo(0, h);
    for (var i = 0; i <= 24; i++) {
      p.lineTo(w * i / 24, h * y + sin(i / 24 * pi * 2.2 + ph) * h * amp);
    }
    c.drawPath(p..lineTo(w, h), fill(col));
  }

  void cloud(double x, double y, double r, [Color col = Colors.white]) {
    for (final (dx, dy, m) in [(-1.0, .15, .75), (0.0, 0.0, 1.0), (1.05, .2, .7)]) {
      c.drawCircle(Offset(w * x + dx * r * w, h * y + dy * r * w), r * w * m, fill(alpha(col, .92)));
    }
  }

  switch (k) {
    case 0:
      sky(const Color(0xFF6EC6FF), const Color(0xFFFFE3B0));
      c.drawCircle(Offset(w * .77, h * .22), w * .11, fill(Pal.sun));
      cloud(.25, .2, .06);
      cloud(.55, .33, .04);
      hill(.62, .07, .4, const Color(0xFF8FD16A));
      hill(.74, .06, 2.6, const Color(0xFF5DB453));
      hill(.88, .05, 4.4, const Color(0xFF3C9147));
      pet(c, Offset(w * .3, h * .7), w * .14, 4);
      pet(c, Offset(w * .68, h * .8), w * .12, 7);
    case 1:
      sky(const Color(0xFF9BE4F5), const Color(0xFFD8F7FF));
      cloud(.7, .16, .07);
      hill(.45, .02, 0, const Color(0xFF3FB0DC));
      hill(.62, .025, 2, const Color(0xFF2492C6));
      hill(.8, .02, 4, const Color(0xFF1873A6));
      c.drawPath(polygon([Offset(w * .28, h * .56), Offset(w * .72, h * .56), Offset(w * .62, h * .68), Offset(w * .36, h * .68)]), fill(const Color(0xFFB2503B)));
      c.drawLine(Offset(w * .5, h * .56), Offset(w * .5, h * .14), stroke(const Color(0xFF6B4A2B), w * .02));
      c.drawPath(polygon([Offset(w * .52, h * .17), Offset(w * .74, h * .52), Offset(w * .52, h * .52)]), fill(Colors.white));
      c.drawPath(polygon([Offset(w * .48, h * .22), Offset(w * .3, h * .52), Offset(w * .48, h * .52)]), fill(Pal.coral));
      for (final (x, y) in [(.18, .86), (.8, .8)]) {
        c.drawOval(Rect.fromCenter(center: Offset(w * x, h * y), width: w * .15, height: h * .08), fill(Pal.orange));
        c.drawPath(polygon([Offset(w * (x + .06), h * y), Offset(w * (x + .13), h * (y - .04)), Offset(w * (x + .13), h * (y + .04))]), fill(Pal.orange));
        c.drawCircle(Offset(w * (x - .04), h * (y - .01)), w * .01, fill(Pal.ink));
      }
    case 2:
      sky(const Color(0xFF1B1F52), const Color(0xFF6C4AA5));
      final r = Random(4);
      for (var i = 0; i < 34; i++) {
        c.drawCircle(Offset(r.nextDouble() * w, r.nextDouble() * h * .6), w * (.004 + r.nextDouble() * .006), fill(alpha(Colors.white, .85)));
      }
      c.drawCircle(Offset(w * .72, h * .24), w * .13, fill(const Color(0xFFFFF1C4)));
      c.drawCircle(Offset(w * .77, h * .2), w * .11, fill(const Color(0xFF2A2B66)));
      hill(.7, .06, 1, const Color(0xFF3B2F77));
      hill(.84, .04, 3, const Color(0xFF241D52));
      pet(c, Offset(w * .32, h * .66), w * .16, 8);
    default:
      sky(const Color(0xFFFFD9E8), const Color(0xFFFFF4D6));
      hill(.72, .03, 1, const Color(0xFF9AD66B));
      for (final (x, y, col) in [(.18, .5, Pal.coral), (.5, .34, Pal.violet), (.82, .48, Pal.sun)]) {
        final q = Offset(w * x, h * y);
        c.drawLine(q, Offset(w * x, h * .95), stroke(const Color(0xFF3C9147), w * .022));
        for (var i = 0; i < 8; i++) {
          c.drawCircle(q + Offset.fromDirection(i * pi / 4, w * .085), w * .055, fill(col));
        }
        c.drawCircle(q, w * .06, fill(shade(col, -.45)));
      }
      hill(.92, .02, 3, const Color(0xFF6CB84C));
      pet(c, Offset(w * .34, h * .84), w * .1, 9);
      pet(c, Offset(w * .67, h * .82), w * .1, 6);
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .74, o = Offset((s.width - u) / 2, (s.height - u) / 2), k = u / 3;
  c.save();
  c.translate(s.width / 2, s.height / 2);
  c.rotate(.12);
  c.translate(-s.width / 2, -s.height / 2);
  rr(c, (o & Size(u, u)).inflate(7), 14, const Color(0xFF3A2414));
  for (var i = 0; i < 9; i++) {
    if (i == 5) continue;
    final d = i == 8 ? 5 : i;
    final r = Rect.fromLTWH(o.dx + d % 3 * k, o.dy + d ~/ 3 * k, k, k).deflate(1.5);
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(k * .12)));
    c.translate(o.dx + (d % 3 - i % 3) * k, o.dy + (d ~/ 3 - i ~/ 3) * k);
    _paintScene(c, Size(u, u), 0);
    c.restore();
  }
  c.restore();
}
