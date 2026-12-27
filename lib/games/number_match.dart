import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/number_match.dart';

const matchDef = GameDef(
  id: 'match',
  title: 'Number Match',
  color: Color(0xFF0FA3D9),
  card: Color(0xFF00C2EE),
  ink: Color(0xFFFFFFFF),
  goal: 'Pair equal numbers or pairs that make ten',
  howTo: [
    'Tap two numbers that are the same, or that add up to 10.',
    'They must be neighbors in a line, or have only empty squares between them. The end of a row connects to the start of the next one.',
    'No pairs left? Press Add to copy the remaining numbers to the end.',
  ],
  create: MatchGame.new,
  thumb: _thumb,
  wide: true,
);

class MatchGame extends MiniGame {
  late NumberMatch z;
  late Grid g;
  int _sel = -1, _goal = 0, _cleared = 0, _adds = 3;
  double _scroll = 0, _scrollTo = 0;
  Offset? _down0;
  double _downScroll = 0;
  bool _dragged = false;
  final _lines = <(int, int, double)>[];
  final _born = <double>[]; // time each cell appeared
  (int, int)? _tip;
  double _tipAt = -9, _shakeAt = -9;
  int _shakeI = -1;
  final _drop = <double>[]; // extra y offset per cell while rows close up

  @override
  Color get bg => const Color(0xFFE2F4FC);

  @override
  void start() {
    final n = NumberMatch.w * spec.lerpInt(3, 6);
    _adds = spec.t < .3 ? 5 : (spec.t < .7 ? 4 : 3);
    z = NumberMatch.deal(rng, n);
    final can = NumberMatch.simulate(z, _adds, Random(spec.seed));
    _goal = max(12, (can * (.5 + spec.t * .4)).floor() ~/ 2 * 2);
    _fill(0);
  }

  void _fill(int from) {
    while (_born.length < z.cells.length) {
      _born.add(time + (_born.length - from) * .018);
      _drop.add(0);
    }
  }

  @override
  void layout() {
    final cell = min((size.width - 24) / 9, 48.0);
    g = Grid(9, 99, cell, Offset((size.width - cell * 9) / 2, 12));
    _clamp();
  }

  void _clamp() {
    final rows = (z.cells.length / 9).ceil();
    final maxS = max(0.0, rows * g.cell + 30 - size.height);
    _scrollTo = _scrollTo.clamp(0, maxS);
  }

  @override
  List<Chip2> chips() => [
        Chip2('To clear', '${max(0, _goal - _cleared)}', color: const Color(0xFF0B7FAB)),
        Chip2('Pairs now', '${z.pairs().length}'),
      ];

  @override
  void onDown(Offset p) {
    _down0 = p;
    _downScroll = _scrollTo;
    _dragged = false;
  }

  @override
  void onMove(Offset p) {
    if (_down0 == null) return;
    final d = p - _down0!;
    if (d.dy.abs() > 14) _dragged = true;
    if (_dragged) {
      _scrollTo = _downScroll - d.dy;
      _clamp();
      _scroll = _scrollTo;
    }
  }

  @override
  void onUp(Offset p) {
    if (_dragged) return;
    final i = g.hit(p + Offset(0, _scroll));
    if (i < 0 || i >= z.cells.length || z.cells[i] == 0) return;
    if (_sel == i) {
      _sel = -1;
    } else if (_sel < 0) {
      _sel = i;
      sfx(Sfx.select);
    } else if (z.canPair(_sel, i)) {
      _pair(_sel, i);
      return;
    } else {
      if (z.fits(_sel, i)) {
        _shakeAt = time;
        _shakeI = i;
        sfx(Sfx.wrong, volume: .5);
        _sel = -1;
      } else {
        _sel = i;
        sfx(Sfx.select);
      }
    }
    buzz();
  }

  void _pair(int a, int b) {
    _tip = null;
    _sel = -1;
    _lines.add((min(a, b), max(a, b), time));
    for (final i in [a, b]) fx.burst(g.ofIndex(i).center - Offset(0, _scroll), const Color(0xFF0FA3D9), n: 7, speed: 110, size: 4);
    z.cells[a] = z.cells[b] = 0;
    _cleared += 2;
    sfx(Sfx.merge(min(9, _cleared * 9 ~/ _goal)));
    buzz(1);
    after(.32, () {
      _lines.clear();
      final gone = z.dropEmptyRows();
      for (final r in gone.reversed) {
        final len = min(9, _born.length - r * 9);
        _born.removeRange(r * 9, r * 9 + len);
        _drop.removeRange(r * 9, r * 9 + len);
        for (var i = r * 9; i < _drop.length; i++) _drop[i] += g.cell;
        sfx(Sfx.clear);
        fx.say('Row cleared', Offset(size.width / 2, (r + .5) * g.cell + 12 - _scroll), const Color(0xFF0B7FAB), size: 22);
      }
      _clamp();
      _checkEnd();
      refresh();
    });
    refresh();
  }

  void _checkEnd() {
    if (_cleared >= _goal || z.cells.every((x) => x == 0)) {
      win(stars: min(3, 1 + _adds), note: '$_cleared numbers cleared');
    } else if (_adds == 0 && z.pairs().isEmpty) {
      after(.6, () => lose('No pairs left'));
    }
  }

  void _add() {
    if (!ready || _adds == 0) return;
    if (z.cells.length > 170) {
      host.toast('The board is full, find a pair first');
      return;
    }
    _adds--;
    final n = z.cells.length;
    z.addAgain();
    _fill(n);
    _scrollTo = 1e9;
    _clamp();
    sfx(Sfx.whoosh);
    wake(2);
    refresh();
    after(.8, _checkEnd);
  }

  @override
  bool hint() {
    if (_lines.isNotEmpty) return false;
    final p = z.pairs().firstOrNull;
    if (p == null) {
      if (_adds == 0) return false;
      _add();
      return true;
    }
    if (_tip != null) {
      _pair(p.$1, p.$2);
      return true;
    }
    _tip = p;
    _tipAt = time;
    final y = (p.$1 ~/ 9) * g.cell;
    if (y < _scroll || y > _scroll + size.height - g.cell * 2) {
      _scrollTo = y - g.cell * 2;
      _clamp();
    }
    return true;
  }

  @override
  List<Tool> tools() => [Tool(Icons.add_rounded, 'Add', _add, badge: '$_adds', enabled: _adds > 0), hintTool()];

  @override
  void update(double dt) {
    _scroll = approach(_scroll, _scrollTo, dt, 12);
    for (var i = 0; i < _drop.length; i++) _drop[i] = approach(_drop[i], 0, dt, 12);
    if (_tip != null) wake(.5);
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    const ink = Color(0xFF14405A);
    c.save();
    c.clipRect(Offset.zero & size);
    c.translate(0, -_scroll);
    final rows = max((size.height / cell).ceil() + (_scroll / cell).ceil(), (z.cells.length / 9).ceil());
    for (var i = 0; i < rows * 9; i++) {
      final r = g.ofIndex(i);
      if (r.bottom < _scroll || r.top > _scroll + size.height) continue;
      final k = appear(i % 9 + i ~/ 9, step: .02);
      if (k > 0) at(c, r.center, k, () => rr(c, Rect.fromCenter(center: Offset.zero, width: cell - 2, height: cell - 2), 6, alpha(Colors.white, .7)));
    }
    for (final (a, b, t) in _lines) {
      final f = easeOut((time - t) / .18), fade = 1 - clamp01((time - t - .16) / .16);
      final pa = g.ofIndex(a).center, pb = g.ofIndex(b).center;
      if (a ~/ 9 == b ~/ 9 || a % 9 == b % 9 || (a % 9 - b % 9).abs() == b ~/ 9 - a ~/ 9) {
        c.drawLine(pa, Offset.lerp(pa, pb, f)!, stroke(alpha(Pal.sun, fade), cell * .22));
      } else {
        c.drawLine(pa, Offset.lerp(pa, Offset(g.rect.right, pa.dy), f)!, stroke(alpha(Pal.sun, fade), cell * .22));
        c.drawLine(pb, Offset.lerp(pb, Offset(g.rect.left, pb.dy), f)!, stroke(alpha(Pal.sun, fade), cell * .22));
      }
    }
    for (var i = 0; i < z.cells.length; i++) {
      if (z.cells[i] == 0) continue;
      final k = backOut((time - _born[i] - .15) / .3);
      if (k <= 0) continue;
      var p = g.ofIndex(i).center + Offset(0, _drop[i]);
      if (p.dy + cell < _scroll || p.dy - cell > _scroll + size.height) continue;
      if (i == _shakeI && time - _shakeAt < .35) p += Offset(sin(time * 60) * 4, 0);
      final tip = _tip != null && (_tip!.$1 == i || _tip!.$2 == i);
      final on = i == _sel || tip;
      at(c, p, k * (on ? 1.06 + (tip ? .06 * sin((time - _tipAt) * 7) : 0) : 1), () {
        if (on) {
          tile(c, Rect.fromCenter(center: Offset.zero, width: cell - 3, height: cell - 3), 9, tip ? Pal.sun : const Color(0xFF0FA3D9), depth: .08, shine: false);
        }
        text(c, '${z.cells[i]}', Offset.zero, cell * .56, on && !tip ? Colors.white : ink);
      });
    }
    c.restore();
  }
}

/// The menu picture: 5 by 4 square cells from edge to edge, standing on the
/// bottom. A wide picture gets more columns, so the buttons on top stay clear.
void _thumb(Canvas c, Size s) {
  const v = [
    [2, 8, 4, 9, 3, 6, 1, 5],
    [4, 1, 2, 7, 6, 3, 8, 2],
    [6, 3, 8, 5, 1, 9, 4, 7],
    [1, 7, 9, 1, 8, 2, 5, 3],
  ];
  final room = s.height * (s.width > s.height * 1.25 ? .79 : 1);
  var cols = 5;
  while (cols < 8 && s.width / cols * 4 > room) cols++;
  final u = s.width / cols, top = s.height - u * 4;
  Rect cell(int x, int y) => Rect.fromLTWH(x * u, top + y * u, u, u);
  c.drawRect(Rect.fromLTRB(0, top, s.width, s.height), fill(Colors.white));
  for (final (x, y, col) in const [(0, 0, Color(0xFFBDE9FA)), (1, 0, Color(0xFFBDE9FA)), (3, 1, Pal.sun), (1, 3, Pal.sun)]) {
    c.drawRect(cell(x, y), fill(col));
  }
  final line = stroke(const Color(0xFFC9E6F1), u * .035, cap: StrokeCap.butt);
  for (var x = 1; x < cols; x++) c.drawLine(Offset(x * u, top), Offset(x * u, s.height), line);
  for (var y = 1; y < 4; y++) c.drawLine(Offset(0, top + y * u), Offset(s.width, top + y * u), line);
  // The cleared 8 between the two sevens lies behind the line.
  text(c, '${v[2][2]}', cell(2, 2).center, u * .6, const Color(0xFFB9CBD6));
  c.drawLine(cell(3, 1).center, cell(1, 3).center, stroke(Pal.sun, u * .26));
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < cols; x++) {
      if (x == 2 && y == 2) continue;
      text(c, '${v[y][x]}', cell(x, y).center, u * .6, const Color(0xFF14405A));
    }
  }
}
