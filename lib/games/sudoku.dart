import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/sudoku.dart';

const sudokuDef = GameDef(
  id: 'sudoku',
  title: 'Sudoku',
  color: Color(0xFF2D8CF0),
  card: _cardBlue,
  ink: Color(0xFFC9F4FF),
  goal: 'Fill the grid with 1 to 9',
  howTo: [
    'Every row, column and 3 by 3 box holds the numbers 1 to 9 once.',
    'Tap a square, then tap a number below the grid.',
    'Switch on notes to pencil in options. Three mistakes end the round.',
  ],
  create: SudokuGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
);

class SudokuGame extends MiniGame {
  late Sudoku z;
  late List<int> v;
  late List<int> notes; // bit mask per cell
  late Grid g;
  late List<double> pop;
  int _sel = -1, _lives = 3, _bad = -1, _badV = 0;
  double _badAt = -9;
  bool _note = false;
  final _undo = <(int, int, int)>[];
  final _wave = <(int, double)>[]; // origin cell, start
  final _pad = <Rect>[];

  @override
  Color get bg => const Color(0xFFDDF1FE);
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  @override
  void start() {
    z = Sudoku.generate(rng, (56 - spec.t * 32).round());
    v = [...z.puzzle];
    notes = List.filled(81, 0);
    pop = List.filled(81, 1);
  }

  @override
  void layout() {
    final padH = min(64.0, size.height * .13);
    g = Grid.fit(size, 9, 9, pad: 12, bottom: padH + 8);
    final w = (size.width - 20) / 9;
    _pad
      ..clear()
      ..addAll([for (var i = 0; i < 9; i++) Rect.fromLTWH(10 + i * w, size.height - padH - 4, w, padH).deflate(2)]);
  }

  int _left(int d) => 9 - v.where((x) => x == d).length;

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    if (i >= 0) {
      _sel = i;
      sfx(Sfx.tick);
      return;
    }
    for (var d = 1; d <= 9; d++) {
      if (_pad[d - 1].inflate(3).contains(p)) _enter(d);
    }
  }

  void _enter(int d) {
    if (_sel < 0 || z.puzzle[_sel] != 0 || v[_sel] != 0 || _left(d) <= 0) return;
    if (_note) {
      _undo.add((_sel, v[_sel], notes[_sel]));
      notes[_sel] ^= 1 << d;
      sfx(Sfx.tick);
      refresh();
      return;
    }
    if (z.solution[_sel] != d) {
      _bad = _sel;
      _badV = d;
      _badAt = time;
      _lives--;
      sfx(Sfx.wrong);
      buzz(2);
      fx.shake(8);
      if (_lives == 0) after(.6, () => lose('Three mistakes'));
      refresh();
      return;
    }
    _put(_sel, d);
  }

  void _put(int i, int d) {
    _undo.removeWhere((u) => u.$1 == i);
    v[i] = d;
    notes[i] = 0;
    pop[i] = 0;
    for (var j = 0; j < 81; j++) if (_peer(i, j)) notes[j] &= ~(1 << d);
    sfx(Sfx.place);
    buzz();
    var done = false;
    for (final f in [(int j) => j ~/ 9 == i ~/ 9, (int j) => j % 9 == i % 9, (int j) => _box(j) == _box(i)]) {
      if ([for (var j = 0; j < 81; j++) if (f(j)) j].every((j) => v[j] != 0)) done = true;
    }
    if (done) {
      _wave.add((i, time));
      wake(1.5); // The wave needs longer than a touch keeps the picture moving.
      sfx(Sfx.star);
    }
    if (!v.contains(0)) {
      _wave.add((i, time));
      sfx(Sfx.combo);
      after(.9, () => win(stars: _lives, note: _lives == 3 ? 'No mistakes at all' : 'Grid complete'));
    }
    refresh();
  }

  int _box(int i) => (i ~/ 27) * 3 + (i % 9) ~/ 3;
  bool _peer(int a, int b) => a ~/ 9 == b ~/ 9 || a % 9 == b % 9 || _box(a) == _box(b);

  @override
  bool hint() {
    var i = _sel >= 0 && v[_sel] == 0 ? _sel : -1;
    if (i < 0) {
      final o = [for (var j = 0; j < 81; j++) if (v[j] == 0) j];
      if (o.isEmpty) return false;
      i = o[Random().nextInt(o.length)];
    }
    _sel = i;
    _put(i, z.solution[i]);
    fx.ring(g.ofIndex(i).center, Pal.sun, size: g.cell * 1.2);
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_undo.isEmpty || over) return;
          final (i, _, n) = _undo.removeLast();
          notes[i] = n;
          sfx(Sfx.undo);
          refresh();
          wake();
        }, enabled: _undo.isNotEmpty),
        Tool(Icons.edit_rounded, _note ? 'Notes on' : 'Notes', () {
          _note = !_note;
          refresh();
          wake();
        }, active: _note),
        hintTool(),
      ];

  @override
  void update(double dt) {
    for (var i = 0; i < 81; i++) if (pop[i] < 1) pop[i] = min(1, pop[i] + dt / .25);
    _wave.removeWhere((w) => time - w.$2 > 1.4);
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    const ink = Color(0xFF1D2B53);
    rr(c, g.rect.inflate(5), 12, alpha(ink, clamp01(time * 3)));
    final selV = _sel >= 0 ? v[_sel] : 0;
    for (var i = 0; i < 81; i++) {
      final k = appear(i % 9 + i ~/ 9, step: .03);
      if (k <= 0) continue;
      final r = g.ofIndex(i);
      at(c, r.center, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell - 1, height: cell - 1);
        var col = (i ~/ 27 + (i % 9) ~/ 3).isEven ? Colors.white : const Color(0xFFF0F6FF);
        if (_sel >= 0) {
          if (i == _sel) {
            col = const Color(0xFFFFE08A);
          } else if (selV != 0 && v[i] == selV) {
            col = const Color(0xFFA9D2FF);
          } else if (_peer(i, _sel)) {
            col = const Color(0xFFDCEBFF);
          }
        }
        for (final (o, t) in _wave) {
          final d = ((o % 9 - i % 9).abs() + (o ~/ 9 - i ~/ 9).abs()) * .05, a = (time - t - d) / .4;
          if (a > 0 && a < 1) col = Color.lerp(col, Pal.sun, sin(a * pi))!;
        }
        c.drawRect(b, fill(col));
        if (i == _bad && time - _badAt < .8) {
          c.drawRect(b, fill(alpha(Pal.red, .85 * (1 - (time - _badAt) / .8))));
          text(c, '$_badV', Offset.zero, cell * .62, Colors.white);
        } else if (v[i] != 0) {
          text(c, '${v[i]}', Offset.zero, cell * .62, z.puzzle[i] != 0 ? ink : const Color(0xFF2D7BEA),
              bold: true, scale: pop[i] < 1 ? 1.6 - .6 * easeOut(pop[i]) : 1);
        } else if (notes[i] != 0) {
          for (var d = 1; d <= 9; d++) {
            if (notes[i] >> d & 1 == 0) continue;
            text(c, '$d', Offset(((d - 1) % 3 - 1) * cell * .29, ((d - 1) ~/ 3 - 1) * cell * .29), cell * .25, const Color(0xFF6C7BA8));
          }
        }
      });
    }
    final a = clamp01((time - .5) * 3);
    for (final k in [3, 6]) {
      final s = stroke(alpha(ink, a), 2.6);
      c.drawLine(Offset(g.rect.left, g.origin.dy + k * cell), Offset(g.rect.right, g.origin.dy + k * cell), s);
      c.drawLine(Offset(g.origin.dx + k * cell, g.rect.top), Offset(g.origin.dx + k * cell, g.rect.bottom), s);
    }
    for (var d = 1; d <= 9; d++) {
      final k = appear(d + 12, step: .03), left = _left(d);
      if (k <= 0) continue;
      final r = _pad[d - 1];
      at(c, r.center, k * (left == 0 ? .8 : 1), () {
        final b = r.shift(-r.center);
        rr(c, b, 11, left == 0 ? const Color(0xFFB4D8F1) : (_note ? const Color(0xFFFFE9B0) : Colors.white));
        text(c, '$d', Offset(0, -b.height * .08), b.height * .46, left == 0 ? alpha(Colors.white, .85) : ink);
        if (left > 0) text(c, '$left', Offset(0, b.height * .3), b.height * .2, const Color(0xFF7C8BB5));
      });
    }
  }
}

const _cardBlue = Color(0xFF0A6CFF);

/// The menu picture: the upper left corner of a tilted board running off the
/// card, with a pencil that has just filled in a number.
void _thumb(Canvas c, Size s) {
  const rows = ['6.578.1.3', '78..164.9', '21.4.36.8', '9.18.25.4', '.3796.8.2', '82.1.59.7'];
  const tilt = -.25, dark = Color(0xFF3B4452);
  final u = s.shortestSide * .275, frame = u * .15;
  c.save();
  if (artBack) {
    c.clipRect(Offset.zero & s);
    c.drawRect(Offset.zero & s, fill(_cardBlue));
  }
  // The corner sits low enough for the rising top edge to stay in the picture.
  c.translate(s.width * .07, s.width * .93 * tan(-tilt) + s.height * .05);
  c.rotate(tilt);
  c.translate(frame, frame);
  if (artBack) c.drawRect(Rect.fromLTRB(-frame, -frame, u * 9 + frame, u * 9 + frame), fill(dark));
  const sr = 1, sc = 1; // The number being written.
  for (var i = 0; artBack && i < rows.length * 9; i++) {
    final y = i ~/ 9, x = i % 9;
    final cell = Rect.fromLTWH(x * u, y * u, u, u);
    c.drawRect(cell, fill((x ~/ 3 + y ~/ 3).isEven ? const Color(0xFFCBF3FF) : Colors.white));
    if (rows[y][x] != '.') text(c, rows[y][x], cell.center, u * .64, y == sr && x == sc ? _cardBlue : dark);
  }
  for (final bold in [if (artBack) ...[false, true]]) {
    final pen = stroke(bold ? dark : const Color(0xFFA5D6E8), u * (bold ? .08 : .045), cap: StrokeCap.butt);
    for (var i = 1; i < 9; i++) {
      if ((i % 3 == 0) != bold) continue;
      c.drawLine(Offset(i * u, 0), Offset(i * u, u * 9), pen);
      c.drawLine(Offset(0, i * u), Offset(u * 9, i * u), pen);
    }
  }

  // Pencil, with its tip at the new number.
  c.translate((sc + .8) * u, (sr + .8) * u);
  c.rotate(artSplit ? 1.02 : 1.08);
  // The pencil is short on the menu: it ends just outside the card.
  final w = u * .27, end = u * (artSplit ? 1.36 : 2.1);
  if (!artFront) return c.restore();
  c.drawPath(polygon([Offset.zero, Offset(u * .55, -w), Offset(u * .55, w)]), fill(const Color(0xFFFFE3BC)));
  c.drawPath(polygon([Offset.zero, Offset(u * .2, -w * .37), Offset(u * .2, w * .37)]), fill(dark));
  for (final (k, col) in const [(0, Color(0xFFFFB92E)), (1, Color(0xFFFFD35C)), (2, Color(0xFFF59E1B))]) {
    c.drawRect(Rect.fromLTWH(u * .55, -w + k * w * 2 / 3, end - u * .55, w * 2 / 3 + .4), fill(col));
  }
  c.drawRect(Rect.fromLTRB(end, -w, end + u * .22, w), fill(const Color(0xFFD9E2EC)));
  c.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(end + u * .22, -w, end + u * .62, w), topRight: Radius.circular(w * .6), bottomRight: Radius.circular(w * .6)),
      fill(const Color(0xFFFF9FB8)));
  c.restore();
}
