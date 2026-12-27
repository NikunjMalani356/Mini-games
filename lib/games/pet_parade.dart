import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/zoo.dart';
import '../logic/pets.dart';

const petsDef = GameDef(
  id: 'pets', // Saved levels hang on this id, so it stays.
  title: 'Zoodoku',
  color: Color(0xFFF4739E),
  card: _cardBase,
  ink: Color(0xFFFFFFFF),
  goal: 'Find the one spot for every animal',
  howTo: [
    'Each row, column and color area holds exactly one animal.',
    'Animals never touch each other, not even at a corner.',
    'Tap a cell to cross it out, tap again to clear it. Double tap to place the animal. Swipe to cross out or clear many cells.',
  ],
  create: PetsGame.new,
  thumb: _thumb,
  wide: true,
);

const _areas = [
  Color(0xFFC36BAE), Color(0xFFE59B38), Color(0xFF6CC5F3), Color(0xFFFFABC8), Color(0xFFF0D066), //
  Color(0xFF86CB6E), Color(0xFFF0776A), Color(0xFF4FBDB2), Color(0xFF9A8FE6), Color(0xFFB88B69),
];

const _doubleTap = .38; // seconds
const _brown = Color(0xFF8A5550), _miss = Color(0xFFFF6A2B);

class PetsGame extends MiniGame {
  late Pets z;
  late Grid g;

  /// 0 empty, 1 cross, 2 animal, 4 wrong guess.
  late List<int> st;
  late List<double> pop;

  /// Crosses on their way out, 1 to 0.
  late List<double> fade;

  /// Which animal lives in each color area.
  late List<int> kind;

  /// Areas in the order their animals were found, with the time of each find.
  final _found = <int>[];
  final _cheer = <int, double>{};
  final _undo = <List<int>>[];
  final _marked = <int>{};
  int _lives = 3, _drag = -1, _streak = 0, _score = 0;
  int _lostCell = -1;

  /// The cell of the last single tap: a second tap in time turns it into an animal.
  int _tapCell = -1, _tapGain = 0;
  double _tapAt = -9;
  double _lostAt = -9, _wonAt = double.infinity, _watchAt = -9;
  Offset _watch = Offset.zero;
  bool _painted = false;

  /// What the running swipe does: 1 crosses out, 0 clears, -1 not decided yet.
  int _brush = -1;
  Offset _last = Offset.zero;
  double _nextAt = 0;

  // Vertical places of the parts above the board.
  double _livesY = 0, _rulesY = 0, _rulesH = 0, _slot = 0;
  late Rect _panel;

  @override
  Color get bg => const Color(0xFFF7F2EE);
  @override
  Color? get softInk => _brown;
  @override
  int? get softScore => _score;
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  /// The animals never stand still.
  @override
  bool get realtime => true;

  @override
  void start() {
    z = Pets.generate(rng, spec.lerpInt(5, 10));
    st = List.filled(z.n * z.n, 0);
    pop = List.filled(z.n * z.n, 1);
    fade = List.filled(z.n * z.n, 0);
    // Mixed animals on every level, but none on a tile of its own color.
    double gap(Color a, Color b) => (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();
    final free = List.generate(zooCount, (i) => i)..shuffle(rng);
    kind = [];
    for (var a = 0; a < z.n; a++) {
      final k = free.firstWhere((k) => gap(zooColors[k], _areas[a]) > .5, orElse: () => free.first);
      free.remove(k);
      kind.add(k);
    }
  }

  @override
  void layout() {
    final w = min(size.width, 560.0), n = z.n;
    final tight = size.height < 560;
    const livesH = 38.0, pad = 10.0;
    _rulesH = tight ? 52 : 62;
    _slot = min(34.0, (w - 80) / n);
    final tab = _slot + 6;
    final above = livesH + _rulesH + tab + pad * 2;
    final cell = min((w - 24 - pad * 2) / n, (size.height - above - 26) / n);
    final board = cell * n;
    _slot = min(_slot, (board + pad * 2 - 26 - 52) / n); // The tab stays narrower than the board.
    // Whatever height is left goes between the parts.
    final gapY = max(6.0, min(34.0, (size.height - above - board) / 5));
    final all = livesH + _rulesH + tab + pad * 2 + board + gapY * 2;
    var y = max(4.0, (size.height - all) / 2 - gapY * .4);
    _livesY = y + livesH / 2;
    y += livesH + gapY * .8;
    _rulesY = y;
    y += _rulesH + gapY * 1.2 + tab + pad;
    g = Grid(n, n, cell, Offset((size.width - board) / 2, y));
    _panel = g.rect.inflate(pad);
  }

  void _set(int i, int v) {
    st[i] = v;
    pop[i] = 0;
  }

  void _mark(int i) {
    _set(i, 1);
    if (_marked.add(i)) _score += 5;
  }

  void _look(Offset p) {
    _watch = p;
    _watchAt = time;
  }

  @override
  void onDown(Offset p) {
    _look(p);
    _drag = g.hit(p);
    _last = p;
    _painted = false;
    _brush = -1;
  }

  @override
  void onMove(Offset p) {
    _look(p);
    if (_drag < 0) return;
    // Small steps, so a quick swipe skips no cell.
    final from = _last, steps = max(1, ((p - from).distance / (g.cell * .3)).ceil());
    _last = p;
    var changed = false;
    for (var k = 1; k <= steps; k++) {
      final i = g.hit(Offset.lerp(from, p, k / steps)!);
      if (i < 0 || (i == _drag && !_painted)) continue;
      if (!_painted) {
        _undo.add([...st]);
        _painted = true;
        changed |= _sweep(_drag);
      }
      changed |= _sweep(i);
    }
    if (changed) {
      sfx(Sfx.tick);
      refresh();
    }
  }

  /// One cell under the swipe. The first cell decides: an empty one starts
  /// crossing out, a crossed one starts clearing.
  bool _sweep(int i) {
    if (st[i] > 1) return false;
    if (_brush < 0) _brush = 1 - st[i];
    if (st[i] == _brush) return false;
    // One after the other, even when a quick swipe covers many at once.
    final wait = max(0.0, _nextAt - time);
    _nextAt = time + wait + .07;
    if (_brush == 1) {
      _mark(i);
      pop[i] = -wait / .42;
    } else {
      _clear(i);
      if (fade[i] > 0) fade[i] += wait / .26;
    }
    return true;
  }

  void _clear(int i) {
    fade[i] = clamp01(pop[i]);
    st[i] = 0;
  }

  @override
  void onUp(Offset p) {
    final i = g.hit(p);
    if (_painted || i < 0 || i != _drag) return;
    switch (st[i]) {
      case 0 || 1 when i == _tapCell && time - _tapAt <= _doubleTap:
        // Second half of a double tap: the first tap does not count.
        _tapCell = -1;
        _score -= _tapGain;
        if (_tapGain > 0) _marked.remove(i);
        _place(i);
      case 0 || 1:
        _undo.add([...st]);
        final before = _score;
        st[i] == 0 ? _mark(i) : _clear(i);
        _tapCell = i;
        _tapAt = time;
        _tapGain = _score - before;
        sfx(Sfx.tap);
      case 2: // Tickle it.
        _cheer[z.region[i]] = time;
        sfx(Sfx.bounce);
        buzz();
    }
    refresh();
  }

  void _place(int i, {bool helped = false}) {
    final n = z.n, r = i ~/ n, area = z.region[i], at = g.ofIndex(i).center;
    if (z.solution[r] != i % n) {
      _set(i, 4);
      _lives--;
      _streak = 0;
      _lostAt = time;
      _lostCell = i;
      sfx(Sfx.wrong);
      buzz(2);
      fx.shake(9);
      if (_lives == 0) after(1, () => lose('That animal had another spot'));
      refresh();
      return;
    }
    _set(i, 2);
    _found.add(area);
    // Everybody is happy about a new friend.
    for (final a in _found) _cheer[a] = time + (a == area ? 0 : .18 + .07 * (a % 4));
    final gain = helped ? 50 : 100 + 25 * _streak;
    if (!helped) _streak++;
    _score += gain;
    sfx(Sfx.merge(_found.length + 1));
    buzz(1);
    fx.burst(at, _areas[area], stars: true, n: 18);
    fx.ring(at, _areas[area], size: g.cell);
    fx.say('+$gain', at - Offset(0, g.cell * .5), const Color(0xFF6B2F3A), size: 25);
    if (_found.length == n) {
      _wonAt = time;
      after(.9, () => win(stars: _lives, note: 'Every animal found its home'));
    }
    refresh();
  }

  @override
  bool hint() {
    for (final r in List.generate(z.n, (i) => i)..shuffle()) {
      final i = r * z.n + z.solution[r];
      if (st[i] == 2) continue;
      _place(i, helped: true);
      return true;
    }
    return false;
  }

  /// Undo is about crosses only; found animals and wrong guesses stay.
  bool _changed(List<int> old, int i) => st[i] < 2 && old[i] < 2 && st[i] != old[i];
  bool _differs(List<int> old) => Iterable<int>.generate(st.length).any((i) => _changed(old, i));

  @override
  List<Tool> tools() => [
        hintTool(),
        Tool(Icons.undo_rounded, 'Undo', () {
          if (over) return;
          while (_undo.isNotEmpty) {
            final old = _undo.removeLast();
            if (!_differs(old)) continue;
            for (var i = 0; i < st.length; i++) {
              if (_changed(old, i)) old[i] == 0 ? _clear(i) : _set(i, 1);
            }
            break;
          }
          _tapCell = -1;
          sfx(Sfx.undo);
          refresh();
        }, enabled: _undo.any(_differs), color: const Color(0xFF5BB8EC)),
      ];

  @override
  void update(double dt) {
    for (var i = 0; i < pop.length; i++) {
      if (pop[i] < 1) pop[i] = min(1, pop[i] + dt / (st[i] == 2 ? .28 : .42));
      if (fade[i] > 0) fade[i] = max(0, fade[i] - dt / .26);
    }
  }

  // ---- Painting ----

  /// Draws a cross by hand: first one line, then the other. [t] runs from 0 to 1.
  void _drawCross(Canvas c, Offset p, double r, Color col, double w, double t) {
    final pen = stroke(col, w);
    void line(Offset a, Offset b, double k) {
      if (k > 0) c.drawLine(p + a, p + Offset.lerp(a, b, easeInOut(k))!, pen);
    }

    line(Offset(-r, -r), Offset(r, r), clamp01(t / .5));
    line(Offset(r, -r), Offset(-r, r), clamp01((t - .5) / .5));
  }

  void _paintLives(Canvas c) {
    final k = appear(0, step: .035);
    at(c, Offset(size.width / 2, _livesY), k, () {
      rr(c, Rect.fromCenter(center: Offset.zero, width: 122, height: 38), 19, Colors.white);
      for (var i = 0; i < 3; i++) {
        final p = Offset((i - 1) * 34.0, 0);
        final gone = i >= _lives, t = clamp01((time - _lostAt) / .5);
        if (gone) _paw(c, p, 13, const Color(0xFFFBE9CF));
        if (!gone) _paw(c, p, 13 * (1 + .05 * sin(time * 3 + i)), const Color(0xFFF7A928));
        if (i == _lives && t < 1) _paw(c, p - Offset(0, 16 * t), 13 * (1 + t * .5), alpha(_miss, 1 - t));
      }
    });
  }

  void _paw(Canvas c, Offset p, double r, Color col) {
    final f = fill(col);
    c.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - r * .12)
          ..cubicTo(p.dx + r * .5, p.dy - r * .12, p.dx + r * .95, p.dy + r * .85, p.dx + r * .42, p.dy + r * .88)
          ..quadraticBezierTo(p.dx, p.dy + r * .68, p.dx - r * .42, p.dy + r * .88)
          ..cubicTo(p.dx - r * .95, p.dy + r * .85, p.dx - r * .5, p.dy - r * .12, p.dx, p.dy - r * .12)
          ..close(),
        f);
    for (final s in [-1.0, 1.0]) {
      c.drawOval(Rect.fromCenter(center: p + Offset(s * r * .28, -r * .56), width: r * .42, height: r * .6), f);
      c.drawOval(Rect.fromCenter(center: p + Offset(s * r * .78, -r * .12), width: r * .4, height: r * .54), f);
    }
  }

  void _paintRules(Canvas c) {
    const names = ['1 animal per color', '1 animal per row and column', 'Animals can\'t touch'];
    const marks = ['xxxx@.x..', 'x@x.x..x.', 'xxxx@xxxx'];
    final w = min(size.width - 24, 480.0), left = (size.width - w) / 2;
    at(c, Offset(size.width / 2, _rulesY + _rulesH / 2), appear(2, step: .035), () {
      c.translate(-size.width / 2, -_rulesY - _rulesH / 2);
      rr(c, Rect.fromLTWH(left, _rulesY, w, _rulesH), 14, Colors.white);
      final cw = (w - 24) / 3, h = _rulesH - 12;
      for (var i = 0; i < 3; i++) {
        final b = Rect.fromLTWH(left + 6 + i * (cw + 6), _rulesY + 6, cw, h);
        rr(c, b, 9, const Color(0xFFFAF3EE));
        final u = min(12.0, (h - 8) / 3), o = Offset(b.left + 5, b.center.dy - u * 1.5);
        for (var k = 0; k < 9; k++) {
          final q = Rect.fromLTWH(o.dx + k % 3 * u, o.dy + k ~/ 3 * u, u, u).deflate(.6), m = marks[i][k];
          rr(c, q, 2, m == '.' ? const Color(0xFFDCC1AE) : const Color(0xFFB07048));
          if (m == 'x') cross(c, q.center, u * .2, Colors.white, u * .15);
          if (m == '@') zooHead(c, q.center, u * .42, kind[i]);
        }
        final x = o.dx + u * 3 + 4;
        textLeft(c, names[i], Offset(x, b.center.dy), _rulesH < 60 ? 9.5 : 10.5, _brown, maxWidth: b.right - x - 1);
      }
    });
  }

  /// The white sheet under the board with the row of animals to find on top.
  void _paintPanel(Canvas c) {
    final n = z.n, k = clamp01(time * 3);
    final tw = _slot * n + 26, top = _panel.top - _slot - 6;
    final l = _panel.center.dx - tw / 2, r = l + tw, y = _panel.top;
    const q = 14.0;
    final white = fill(alpha(Colors.white, k));
    c.drawPath(
        Path()
          ..moveTo(l - q, y + 1)
          ..quadraticBezierTo(l, y, l, y - q)
          ..lineTo(l, top + 18)
          ..quadraticBezierTo(l, top, l + 18, top)
          ..lineTo(r - 18, top)
          ..quadraticBezierTo(r, top, r, top + 18)
          ..lineTo(r, y - q)
          ..quadraticBezierTo(r, y, r + q, y + 1)
          ..close(),
        white);
    c.drawRRect(RRect.fromRectAndRadius(_panel, const Radius.circular(18)), white);
    // Found animals first, then the outlines of the missing ones.
    final row = [..._found, for (var a = 0; a < n; a++) if (!_found.contains(a)) a];
    for (final (i, a) in row.indexed) {
      final p = Offset(l + 13 + _slot * (i + .5), top + _slot * .5 + 6), rad = _slot * .37;
      final s = appear(i + 4, step: .035);
      if (s <= 0) continue;
      if (i >= _found.length) {
        zooHead(c, p, rad * s, kind[a], flat: shade(_areas[a], .12));
        continue;
      }
      final age = time - _born(a);
      at(c, p + Offset(0, rad * .92), backOut(age / .4), () {
        final sw = sin(time * 2.2 + a) * .08;
        c.rotate(sw);
        zooHead(c, Offset(0, -rad * .92), rad, kind[a],
            pose: ZooPose(joy: clamp01(2 - age), ear: sw, blink: (time + a) % 3.1 < .13 ? 1 : 0));
      });
      c.drawCircle(p + Offset(rad * .8, rad * .72), rad * .4, fill(Colors.white));
      c.drawCircle(p + Offset(rad * .8, rad * .72), rad * .3, fill(_areas[a]));
    }
  }

  final _bornAt = <int, double>{};
  double _born(int area) => _bornAt.putIfAbsent(area, () => time);

  @override
  void paint(Canvas c) {
    final n = z.n, cell = g.cell;
    _paintLives(c);
    _paintRules(c);
    _paintPanel(c);
    final gap = cell * .035;
    for (var i = 0; i < n * n; i++) {
      final k = appear(i % n + i ~/ n + 3, step: .035);
      if (k <= 0) continue;
      final p = g.ofIndex(i).center;
      at(c, p, k, () => rr(c, Rect.fromCenter(center: Offset.zero, width: cell - gap * 2, height: cell - gap * 2), cell * .085, _areas[z.region[i]]));
      if (st[i] == 0 && fade[i] > 0) _drawCross(c, p, cell * .185, Colors.white, cell * .165, fade[i]);
      final s = pop[i];
      if (s <= 0 || st[i] == 0 || st[i] == 2 || (i == _lostCell && time - _lostAt < .75)) continue;
      final in4 = i == _lostCell ? (time - _lostAt - .75) / .42 : 1.0;
      _drawCross(c, p, cell * .185, st[i] == 4 ? _miss : Colors.white, cell * .165, min(s, in4));
    }
    // A misplaced animal shakes its head and leaves.
    final t = time - _lostAt;
    if (t < .85) {
      final p = g.ofIndex(_lostCell).center + Offset(sin(t * 26) * cell * .07 * clamp01(1.2 - t * 1.6), cell * .03);
      zooHead(c, p, cell * .37 * min(backOut(t / .2), 1 - easeInOut((t - .6) / .25)), kind[z.region[_lostCell]],
          pose: const ZooPose(sad: true));
    }
    // Animals come last, so a hop goes over the tiles around it.
    final watching = time - _watchAt < 1.4 ? _watch : null;
    for (var i = 0; i < n * n; i++) {
      if (st[i] != 2) continue;
      final a = z.region[i], p = g.ofIndex(i).center;
      final s = backOut(pop[i]), cheer = time - (_cheer[a] ?? -99);
      zooAnimal(c, p + Offset(0, cell * .045), cell * .37 * s, kind[a], time,
          seed: a, cheer: cheer < 0 ? 99 : cheer, party: time > _wonAt + 1.4, watch: watching);
    }
  }
}

const _cardBase = Color(0xFF7A4BE3), _cardArea = Color(0xFFFF6FA8);

/// The menu picture: a close-up of a tilted board, every animal in its own cell.
void _thumb(Canvas c, Size s) {
  final u = s.shortestSide, k = u * .35;
  c.save();
  c.clipRect(Offset.zero & s);
  c.drawRect(Offset.zero & s, fill(_cardBase));
  c.translate(s.width / 2, s.height / 2);
  c.rotate(-.1);
  // Cell 0, 0 is in the middle of the picture.
  Offset mid(int col, int row) => Offset(col * k, row * k);
  final far = (s.longestSide / k).ceil() + 1;
  for (var row = 0; row <= far; row++) {
    for (var col = -far; col <= far; col++) {
      if (col >= (row == 0 ? 1 : 0)) c.drawRect(Rect.fromLTWH((col - .5) * k, (row - .5) * k, k + .5, k + .5), fill(_cardArea));
    }
  }
  // The lines fade in below the title.
  final pen = Paint()
    ..strokeWidth = u * .014
    ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [alpha(Colors.white, 0), Colors.white], stops: const [0, .4])
        .createShader(Rect.fromLTRB(-u, -s.height * .56, u, s.height * .5));
  for (var i = -far; i <= far; i++) {
    final l = far * k;
    final x = (i - .5) * k;
    c.drawLine(Offset(x, -l), Offset(x, l), pen);
    c.drawLine(Offset(-l, x), Offset(l, x), pen);
  }
  for (final (x, y) in const [(0, -1), (0, 0), (1, 0), (-1, 1), (-2, 0), (-2, 1), (2, 0), (2, 1)]) {
    cross(c, mid(x, y), k * .17, Colors.white, k * .14);
  }
  for (final (x, y, kind) in const [(-1, 0, 1), (1, 1, 0)]) {
    final p = mid(x, y) + Offset(0, k * .04), r = k * .33;
    for (var i = 0; i < 14; i++) {
      zooHead(c, p + Offset.fromDirection(i * pi / 7, r * .11), r, kind, flat: Colors.white);
    }
    zooHead(c, p, r, kind, pose: const ZooPose(joy: .12));
  }
  c.restore();
}
