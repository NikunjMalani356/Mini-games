import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/nonogram.dart';

const nonogramDef = GameDef(
  id: 'nonogram',
  title: 'Nonogram',
  color: Color(0xFF3F7CF4),
  card: Color(0xFF68D2FA),
  ink: Color(0xFF075988),
  goal: 'Follow the numbers to reveal a picture',
  howTo: [
    'The numbers tell how many squares in a row are filled, in order.',
    'Between two groups there is at least one empty square.',
    'Fill squares or switch to crosses for empty ones. A wrong square costs a heart.',
  ],
  create: NonogramGame.new,
  thumb: _thumb,
  wide: true,
  tall: true,
);

class NonogramGame extends MiniGame {
  late Nonogram z;
  late Grid g;
  late List<int> st; // 0 unknown, 1 filled, 2 cross
  late List<double> pop;
  late List<List<int>> rows, cols;
  bool _fill = true;
  int _lives = 3, _last = -1, _bad = -1;
  double _badAt = -9, _doneAt = 99;
  final _rowAt = <int, double>{}, _colAt = <int, double>{};
  late double _clueW, _clueH;
  late Color _art;

  @override
  Color get bg => const Color(0xFFE3ECFF);
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  @override
  void start() {
    const sizes = [5, 5, 6, 7, 8, 10, 10, 10, 12, 12];
    final n = sizes[(spec.t * 9.4).floor().clamp(0, 9)];
    z = Nonogram.generate(rng, n, spec.level);
    st = List.filled(n * n, 0);
    pop = List.filled(n * n, 1);
    rows = [for (var i = 0; i < n; i++) z.row(i)];
    cols = [for (var i = 0; i < n; i++) z.col(i)];
    _art = Pal.pieces[rng.nextInt(8)];
    for (var i = 0; i < n; i++) _check(i, i, quiet: true);
  }

  @override
  void layout() {
    final mr = rows.map((r) => r.length).reduce(max), mc = cols.map((r) => r.length).reduce(max);
    var cell = min((size.width - 24) / (z.n + mr * .54 + .3), (size.height - 24) / (z.n + mc * .62 + .3));
    cell = min(cell, wide ? 84 : 58);
    _clueW = cell * (mr * .54 + .3);
    _clueH = cell * (mc * .62 + .3);
    g = Grid(z.n, z.n, cell,
        Offset((size.width - cell * z.n - _clueW) / 2 + _clueW, (size.height - cell * z.n - _clueH) / 2 + _clueH));
  }

  @override
  void onDown(Offset p) {
    _last = -1;
    onMove(p);
  }

  int _mode = 0;

  @override
  void onMove(Offset p) {
    final i = g.hit(p);
    if (i < 0 || i == _last) return;
    final first = _last < 0;
    _last = i;
    if (first) {
      _mode = _fill ? 1 : (st[i] == 2 ? 0 : 2);
      if (_fill && st[i] == 2) _mode = -1; // A cross protects its square.
    }
    if (_mode < 0 || st[i] == 1) return;
    if (_mode == 1) {
      if (st[i] != 0) return;
      _put(i);
    } else if (st[i] != _mode) {
      st[i] = _mode;
      pop[i] = 0;
      sfx(Sfx.tick);
    }
  }

  void _put(int i) {
    final n = z.n;
    if (!z.cells[i]) {
      st[i] = 2;
      pop[i] = 0;
      _bad = i;
      _badAt = time;
      _lives--;
      _mode = -1;
      sfx(Sfx.wrong);
      buzz(2);
      fx.shake(8);
      if (_lives == 0) after(.5, () => lose('Out of hearts'));
      refresh();
      return;
    }
    st[i] = 1;
    pop[i] = 0;
    sfx(Sfx.pop, volume: .7);
    buzz();
    _check(i ~/ n, i % n);
    if ([for (var k = 0; k < n * n; k++) k].every((k) => !z.cells[k] || st[k] == 1)) {
      _doneAt = time;
      sfx(Sfx.combo);
      after(1.1, () => win(stars: _lives, note: z.name == null ? 'Picture complete' : "It's a ${z.name!.toLowerCase()}!"));
    }
  }

  void _check(int r, int c, {bool quiet = false}) {
    final n = z.n;
    void line(List<int> idx, Map<int, double> at, int key) {
      if (at.containsKey(key) || !idx.every((i) => !z.cells[i] || st[i] == 1)) return;
      at[key] = time;
      for (final (k, i) in idx.indexed) {
        if (st[i] == 0) {
          st[i] = 2;
          pop[i] = -k * .1;
        }
      }
      if (!quiet) sfx(Sfx.star, volume: .5);
    }

    line([for (var k = 0; k < n; k++) r * n + k], _rowAt, r);
    line([for (var k = 0; k < n; k++) k * n + c], _colAt, c);
  }

  @override
  bool hint() {
    final open = [for (var i = 0; i < st.length; i++) if (z.cells[i] && st[i] != 1) i];
    if (open.isEmpty) return false;
    final i = open[Random().nextInt(open.length)];
    st[i] = 0;
    _put(i);
    fx.ring(g.ofIndex(i).center, Pal.sun, size: g.cell);
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.square_rounded, 'Fill', () {
          _fill = true;
          refresh();
        }, active: _fill, toggle: true),
        Tool(Icons.close_rounded, 'Cross', () {
          _fill = false;
          refresh();
        }, active: !_fill, toggle: true),
        hintTool(),
      ];

  @override
  void update(double dt) {
    for (var i = 0; i < pop.length; i++) {
      if (pop[i] < 1) pop[i] = min(1, pop[i] + dt / .22);
    }
  }

  @override
  void paint(Canvas c) {
    final n = z.n, cell = g.cell;
    const ink = Color(0xFF27336B);
    final fade = 1 - clamp01((time - _doneAt) * 3);
    for (var i = 0; i < n; i++) {
      final k = appear(i, step: .05);
      if (k <= 0) continue;
      final rd = _rowAt.containsKey(i), cd = _colAt.containsKey(i);
      final rb = Rect.fromLTWH(g.origin.dx - _clueW, g.origin.dy + i * cell + 1.5, _clueW - 4, cell - 3);
      final cb = Rect.fromLTWH(g.origin.dx + i * cell + 1.5, g.origin.dy - _clueH, cell - 3, _clueH - 4);
      at(c, rb.centerRight, k, () {
        final b = rb.shift(-rb.centerRight);
        rr(c, b, 7, alpha(rd ? const Color(0xFFCFF3E4) : Colors.white, fade));
        for (final (j, v) in rows[i].reversed.indexed) {
          text(c, '$v', Offset(-cell * (.32 + j * .54), 0), cell * .48, alpha(ink, (rd ? .35 : 1) * fade));
        }
      });
      at(c, cb.bottomCenter, k, () {
        final b = cb.shift(-cb.bottomCenter);
        rr(c, b, 7, alpha(cd ? const Color(0xFFCFF3E4) : Colors.white, fade));
        for (final (j, v) in cols[i].reversed.indexed) {
          text(c, '$v', Offset(0, -cell * (.33 + j * .62)), cell * .48, alpha(ink, (cd ? .35 : 1) * fade));
        }
      });
    }
    rr(c, g.rect.inflate(4), 8, alpha(ink, clamp01(time * 2.5)));
    for (var i = 0; i < n * n; i++) {
      final k = appear(i % n + i ~/ n, step: .03);
      if (k <= 0) continue;
      final r = g.ofIndex(i);
      at(c, r.center, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell - 1.2, height: cell - 1.2);
        c.drawRect(b, fill(Colors.white));
        if (i == _bad && time - _badAt < .7) c.drawRect(b, fill(alpha(Pal.red, 1 - (time - _badAt) / .7)));
        final s = pop[i];
        if (s <= 0) return;
        if (st[i] == 1) {
          final reveal = easeOut((time - _doneAt - (i % n + i ~/ n) * .03) / .3);
          final tone = shade(_art, .22 - .4 * (i ~/ n) / n);
          final w = (cell - 1.2) * (.5 + .5 * backOut(s));
          final col = Color.lerp(ink, tone, reveal)!;
          final bump = reveal > 0 && reveal < 1 ? 1.18 : 1.0;
          rr(c, Rect.fromCenter(center: Offset.zero, width: w * bump, height: w * bump), reveal > 0 ? 0 : cell * .1, col);
          if (reveal == 0) rr(c, Rect.fromLTWH(-w * .36, -w * .38, w * .72, w * .14), 3, alpha(Colors.white, .16));
        } else if (st[i] == 2 && fade > 0) {
          cross(c, Offset.zero, cell * .17 * s, alpha(const Color(0xFF9FB0DD), fade), cell * .07);
        }
      });
    }
    for (var i = 5; i < n; i += 5) {
      final s = stroke(alpha(ink, clamp01((time - .5) * 3) * fade), 2.4);
      c.drawLine(Offset(g.rect.left, g.origin.dy + i * cell), Offset(g.rect.right, g.origin.dy + i * cell), s);
      c.drawLine(Offset(g.origin.dx + i * cell, g.rect.top), Offset(g.origin.dx + i * cell, g.rect.bottom), s);
    }
  }
}

/// A real little puzzle, close up: the numbers on the edges and the heart they give.
/// A fox made of squares: the solved picture, and in the turned up corner the
/// puzzle it came from.
void _thumb(Canvas c, Size s) {
  const fox = [
    '.k.....k.', //
    '.oo...oo.',
    '.ooooooo.',
    '.ooooooo.',
    '.okoooko.',
    '.wwoooww.',
    '..wwkww..',
    '...www...',
  ];
  const sky = [Color(0xFF68D2FA), Color(0xFF79D8FB), Color(0xFF5CC9F6), Color(0xFF90E0FC), Color(0xFF6ED4FA), Color(0xFFABE8FD), Color(0xFF62CDF8)];
  final u = min(s.width / 9, s.height / 9.4), left = (s.width - u * 9) / 2, top = s.height - u * 9.05;
  final x0 = -(left / u).ceil(), x1 = 9 - x0, y0 = -(top / u).ceil(), y1 = 10;
  String at(int x, int y) => x < 0 || x > 8 || y < 0 || y >= fox.length ? '.' : fox[y][x];
  // Lighter at the left, like a picture with sun on it.
  Color? color(int x, int y) => switch (at(x, y)) {
        'o' => Color.lerp(const Color(0xFFFFB52E), const Color(0xFFF4660F), (x * 1.2 + y * .5) / 11),
        'w' => Color.lerp(Colors.white, const Color(0xFFFFE0C2), (x - 3) / 5),
        'k' => const Color(0xFF2C3A55),
        _ => null,
      };
  Rect box(int x, int y) => Rect.fromLTWH(left + x * u, top + y * u, u, u);

  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      // A little wider, so that no line shows between two squares.
      c.drawRect(box(x, y).inflate(.3), fill(color(x, y) ?? sky[(x * 5 + y * 3 + x * y + 700) % sky.length]));
    }
  }
  // The corner below the fold.
  final a = Offset(0, s.height - u * 4.5), b = Offset(u * 4.9 + left * .6, s.height);
  final corner = polygon([a, b, Offset(0, s.height)]);
  c.drawPath(
      corner.shift(Offset(u * .16, -u * .16)),
      fill(const Color(0x66102A44))..maskFilter = MaskFilter.blur(BlurStyle.normal, u * .2));
  c.save();
  c.clipPath(corner);
  c.drawRect(Offset.zero & s, fill(const Color(0xFFB9C6DE)));
  for (var y = y1 - 6; y < y1; y++) {
    for (var x = x0; x < 7; x++) {
      final r = box(x, y).deflate(u * .035), on = at(x, y) != '.';
      c.drawRect(r, fill(on ? const Color(0xFF2C3A55) : Colors.white));
      if (!on && (x + y * 2) % 3 != 0) cross(c, r.center, u * .2, const Color(0xFF8C9CC0), u * .1);
    }
  }
  c.restore();
  c.drawLine(a, b, stroke(Colors.white, u * .16));
}
