import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/shikaku.dart';

const shikakuDef = GameDef(
  id: 'shikaku',
  title: 'Box Cut',
  color: Color(0xFF3A3D98),
  card: Color(0xFF241F59),
  ink: Color(0xFFDA6093),
  goal: 'Cut the board into perfect boxes',
  howTo: [
    'Drag across the grid to draw a box.',
    'Each box holds exactly one number, and that number is how many squares the box covers.',
    'Fill the whole board. Tap a box to remove it.',
  ],
  create: ShikakuGame.new,
  thumb: _thumb,
);

const _tones = [Pal.coral, Pal.sky, Pal.sun, Pal.green, Pal.violet, Pal.orange, Pal.pink, Pal.teal];

class _Placed {
  _Placed(this.b, this.color, this.at);
  final Box b;
  final Color color;
  final double at;
}

class ShikakuGame extends MiniGame {
  late Shikaku z;
  late Grid g;
  final _boxes = <_Placed>[];
  int _a = -1, _b = -1, _next = 0, _hints = 0;
  Box? _bad;
  double _badAt = -9;

  @override
  Color get bg => const Color(0xFF23264F);

  @override
  void start() {
    final n = spec.lerpInt(5, 9), h = n + (spec.t > .3 ? 1 : 0) + (spec.t > .75 ? 1 : 0);
    z = Shikaku.generate(rng, n, h, spec.lerpInt(6, 14));
    _next = rng.nextInt(8);
  }

  @override
  void layout() => g = Grid.fit(size, z.w, z.h, pad: 16, maxCell: 70);

  int get _covered => _boxes.fold(0, (s, p) => s + p.b.area);

  @override
  List<Chip2> chips() => [Chip2('Boxes', '${_boxes.length} / ${z.boxes.length}'), Chip2('Filled', '${_covered * 100 ~/ (z.w * z.h)}%', color: Pal.sun)];

  Box _span(int a, int b) {
    final x1 = min(a % z.w, b % z.w), x2 = max(a % z.w, b % z.w), y1 = min(a ~/ z.w, b ~/ z.w), y2 = max(a ~/ z.w, b ~/ z.w);
    return Box(x1, y1, x2 - x1 + 1, y2 - y1 + 1);
  }

  bool _overlap(Box a, Box b) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
  List<int> _nums(Box b) => [for (final e in z.clue.entries) if (b.has(e.key % z.w, e.key ~/ z.w)) e.value];

  @override
  void onDown(Offset p) {
    _a = _b = g.hit(p);
    if (_a >= 0) sfx(Sfx.tick);
  }

  @override
  void onMove(Offset p) {
    if (_a < 0) return;
    final q = Offset(p.dx.clamp(g.rect.left + 1, g.rect.right - 1), p.dy.clamp(g.rect.top + 1, g.rect.bottom - 1));
    final i = g.hit(q);
    if (i >= 0 && i != _b) {
      _b = i;
      sfx(Sfx.tick);
      buzz();
    }
  }

  @override
  void onUp(Offset p) {
    if (_a < 0) return;
    final b = _span(_a, _b);
    final tap = _a == _b;
    _a = _b = -1;
    if (tap) {
      final hit = _boxes.where((x) => x.b.has(b.x, b.y)).firstOrNull;
      if (hit != null) {
        _boxes.remove(hit);
        sfx(Sfx.undo);
        refresh();
        return;
      }
    }
    final n = _nums(b);
    if (n.length == 1 && n.first == b.area) {
      _place(b);
    } else if (!tap) {
      _bad = b;
      _badAt = time;
      sfx(Sfx.wrong, volume: .6);
      if (n.length == 1) fx.say('${b.area} of ${n.first}', _rect(b).center, Colors.white, size: 20);
    }
  }

  void _place(Box b) {
    _boxes.removeWhere((x) => _overlap(x.b, b));
    _boxes.add(_Placed(b, _tones[_next++ % _tones.length], time));
    sfx(Sfx.merge(min(9, _boxes.length * 9 ~/ z.boxes.length)));
    buzz(1);
    refresh();
    if (_covered == z.w * z.h) after(.4, () => win(stars: _hints == 0 ? 3 : (_hints < 3 ? 2 : 1), note: 'A perfect fit'));
  }

  @override
  bool hint() {
    for (final b in z.boxes) {
      if (_boxes.any((x) => x.b.x == b.x && x.b.y == b.y && x.b.w == b.w && x.b.h == b.h)) continue;
      _hints++;
      _place(b);
      return true;
    }
    return false;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.delete_sweep_rounded, 'Clear', () {
          _boxes.clear();
          sfx(Sfx.whoosh);
          refresh();
          wake();
        }, enabled: _boxes.isNotEmpty && !over),
        hintTool(),
      ];

  Rect _rect(Box b) => Rect.fromLTWH(g.origin.dx + b.x * g.cell, g.origin.dy + b.y * g.cell, b.w * g.cell, b.h * g.cell);

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    rr(c, g.rect.inflate(7), 18, alpha(const Color(0xFF171A3A), clamp01(time * 3)));
    for (var i = 0; i < z.w * z.h; i++) {
      final k = appear(i % z.w + i ~/ z.w, step: .03);
      if (k > 0) at(c, g.ofIndex(i).center, k, () => rr(c, Rect.fromCenter(center: Offset.zero, width: cell - 3, height: cell - 3), cell * .14, const Color(0xFF343872)));
    }
    for (final (i, p) in _boxes.indexed) {
      final r = _rect(p.b).deflate(2);
      var s = .6 + .4 * backOut((time - p.at) / .26);
      if (over) s *= 1 + .06 * max(0, sin(time * 8 - i * .5));
      at(c, r.center, s, () => tile(c, Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), cell * .18, p.color, depth: cell * .08 / r.height, shine: false));
    }
    if (_a >= 0) {
      final b = _span(_a, _b), r = _rect(b).deflate(2), n = _nums(b);
      final good = n.length == 1 && n.first == b.area;
      rr(c, r, cell * .18, alpha(good ? Pal.mint : Colors.white, .5));
      rrStroke(c, r, cell * .18, good ? Pal.mint : Colors.white, 3);
    }
    if (_bad != null && time - _badAt < .45) {
      rrStroke(c, _rect(_bad!).deflate(2).shift(Offset(sin(time * 60) * 4, 0)), cell * .18, alpha(Pal.red, 1 - (time - _badAt) / .45), 4);
    }
    for (final e in z.clue.entries) {
      final k = appear(e.key % z.w + e.key ~/ z.w + 5, step: .035);
      final on = _boxes.any((x) => x.b.has(e.key % z.w, e.key ~/ z.w));
      final p = g.ofIndex(e.key).center;
      if (k > 0) text(c, '${e.value}', p, cell * .48, on ? Pal.ink : Colors.white, scale: k);
    }
    if (_a >= 0 && _a != _b) {
      final b = _span(_a, _b), r = _rect(b);
      final at2 = Offset(r.center.dx, max(18, r.top - 22));
      rr(c, Rect.fromCenter(center: at2, width: 50, height: 30), 15, Colors.white);
      text(c, '${b.area}', at2, 19, Pal.ink);
    }
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .2, o = Offset(s.width * .1, (s.height - u * 4) / 2);
  void b(int x, int y, int w, int h, Color col, String n) {
    final r = Rect.fromLTWH(o.dx + x * u, o.dy + y * u, w * u, h * u).deflate(2);
    tile(c, r, u * .2, col, depth: u * .1 / r.height, shine: false);
    text(c, n, r.topLeft + Offset(u * .46, u * .45), u * .55, Pal.ink);
  }

  b(0, 0, 3, 1, Pal.sky, '3');
  b(3, 0, 1, 3, Pal.coral, '3');
  b(0, 1, 2, 2, Pal.sun, '4');
  b(2, 1, 1, 2, Pal.green, '2');
  b(0, 3, 4, 1, Pal.violet, '4');
}
