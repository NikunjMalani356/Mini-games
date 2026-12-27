import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const mergeDef = GameDef(
  id: 'merge',
  title: 'Number Merge',
  color: Color(0xFFEF7D3A),
  card: Color(0xFF335873),
  ink: Color(0xFFFFBE30),
  goal: 'Link numbers and grow a giant one',
  howTo: [
    'Start on two equal neighbors and drag. Diagonals count too.',
    'After the first two, go on with the same number or the next double.',
    'The chain melts into one bigger number. Reach the target before your moves run out.',
  ],
  create: MergeGame.new,
  thumb: _thumb,
);

Color _tone(int e) => const [
      Color(0xFFFF7B7B), Color(0xFFB07BFF), Color(0xFFFFC53D), Color(0xFF6FD06A), Color(0xFF57BBFF), Color(0xFFFF9F5A), //
      Color(0xFF5C7CFA), Color(0xFFFF6FB1), Color(0xFF20C2A8), Color(0xFFE8590C), Color(0xFF7950F2), Color(0xFFD6336C),
    ][(e - 1) % 12];

String _num(int e) => e < 14 ? '${1 << e}' : '${(1 << e) ~/ 1024}K';

class _C {
  _C(this.e);
  int e; // exponent
  Offset off = Offset.zero;
  double pop = 1;
}

class MergeGame extends MiniGame {
  static const cols = 5, rows = 7;
  late List<_C?> _b;
  late Grid g;
  late int target;
  int _moves = 0, _limit = 0, _best = 0;
  final _chain = <int>[];
  List<int>? _saved;
  bool _busy = false;
  Offset _finger = Offset.zero;

  @override
  Color get bg => const Color(0xFF34435E);

  @override
  void start() {
    target = spec.lerpInt(6, 11);
    _b = [for (var i = 0; i < cols * rows; i++) _C(_fresh(rng))];
    _best = _b.map((c) => c!.e).reduce(max);
    // A simple player shows how many moves the target needs.
    var need = 0;
    for (var run = 0; run < 3; run++) need = max(need, _bot(Random(spec.seed + run)));
    _limit = max(6, (need * (1.75 - spec.t * .55)).ceil() + 2);
  }

  int _fresh(Random r) => 1 + [0, 0, 0, 1, 1, 2, 2, 3][r.nextInt(8)];

  int _bot(Random r) {
    final s = [for (final c in _b) c!.e];
    for (var m = 1; m < 90; m++) {
      final ch = _bestChain(s);
      if (ch.isEmpty) return m;
      final e = _result(ch.map((i) => s[i]));
      _settle(s, ch, e, r);
      if (e >= target) return m;
    }
    return 90;
  }

  void _settle(List<int> s, List<int> ch, int e, Random r) {
    for (final i in ch) s[i] = 0;
    s[ch.last] = e;
    for (var c = 0; c < cols; c++) {
      final col = [for (var y = rows - 1; y >= 0; y--) if (s[y * cols + c] != 0) s[y * cols + c]];
      for (var y = rows - 1, k = 0; y >= 0; y--, k++) s[y * cols + c] = k < col.length ? col[k] : _fresh(r);
    }
  }

  static int _result(Iterable<int> es) {
    final sum = es.fold(0, (a, e) => a + (1 << e));
    var r = 0;
    while ((1 << r) < sum) r++;
    return r;
  }

  static Iterable<int> _near(int i) sync* {
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final x = i % cols + dx, y = i ~/ cols + dy;
        if ((dx != 0 || dy != 0) && x >= 0 && y >= 0 && x < cols && y < rows) yield y * cols + x;
      }
    }
  }

  static List<int> _bestChain(List<int> s) {
    var best = <int>[], sum = 0, nodes = 0;
    void go(List<int> ch, int t) {
      if (++nodes > 9000) return;
      if (ch.length > 1 && t > sum) {
        sum = t;
        best = [...ch];
      }
      if (ch.length > 8) return;
      for (final n in _near(ch.last)) {
        if (ch.contains(n) || !(s[n] == s[ch.last] || (ch.length > 1 && s[n] == s[ch.last] + 1))) continue;
        go([...ch, n], t + (1 << s[n]));
      }
    }

    for (final i in List.generate(s.length, (i) => i)..sort((a, b) => s[b] - s[a])) {
      nodes = 0;
      go([i], 1 << s[i]);
    }
    return best;
  }

  @override
  void layout() => g = Grid.fit(size, cols, rows, pad: 16, maxCell: 82);

  @override
  List<Chip2> chips() => [
        Chip2('Target', _num(target), color: Pal.sun),
        Chip2('Best tile', _num(_best)),
        Chip2('Moves left', '${_limit - _moves}', color: _limit - _moves < 5 ? Pal.coral : null),
      ];

  bool _ok(int i) {
    if (_chain.isEmpty) return true;
    if (_chain.contains(i) || !_near(_chain.last).contains(i)) return false;
    final a = _b[_chain.last]!.e, e = _b[i]!.e;
    return e == a || (_chain.length > 1 && e == a + 1);
  }

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    _finger = p;
    if (i < 0 || _busy) return;
    _chain.add(i);
    sfx(Sfx.merge0);
    buzz();
  }

  @override
  void onMove(Offset p) {
    _finger = p;
    final i = g.hit(p);
    if (i < 0 || _chain.isEmpty || (g.ofIndex(i).center - p).distance > g.cell * .42) return;
    if (_chain.length > 1 && i == _chain[_chain.length - 2]) {
      _chain.removeLast();
      sfx(Sfx.tick);
    } else if (_ok(i)) {
      _chain.add(i);
      sfx(Sfx.merge(_chain.length - 1));
      buzz();
    }
  }

  @override
  void onUp(Offset p) {
    if (_chain.length > 1) {
      _merge([..._chain]);
    }
    _chain.clear();
  }

  void _merge(List<int> ch) {
    _busy = true;
    _saved = [for (final c in _b) c!.e];
    final e = _result(ch.map((i) => _b[i]!.e)), last = ch.last, p = g.ofIndex(last).center;
    for (final i in ch) {
      if (i != last) fx.burst(g.ofIndex(i).center, _tone(_b[i]!.e), n: 6, speed: 120);
      if (i != last) _b[i] = null;
    }
    _b[last]!
      ..e = e
      ..pop = 0;
    _moves++;
    _best = max(_best, e);
    fx.burst(p, _tone(e), n: 12, stars: ch.length > 4);
    if (ch.length > 4) fx.say(ch.length > 6 ? 'Wow!' : 'Great!', p - Offset(0, g.cell * .6), Colors.white);
    sfx(ch.length > 4 ? Sfx.combo : Sfx.clear);
    buzz(1);
    after(.16, () {
      for (var c = 0; c < cols; c++) {
        var w = rows - 1;
        for (var y = rows - 1; y >= 0; y--) {
          final t = _b[y * cols + c];
          if (t == null) continue;
          if (w != y) {
            _b[w * cols + c] = t;
            _b[y * cols + c] = null;
            t.off = Offset(0, (y - w) * g.cell);
          }
          w--;
        }
        for (var y = w, k = 1; y >= 0; y--, k++) {
          _b[y * cols + c] = _C(_fresh(rng))..off = Offset(0, -(w + 1.6) * g.cell - k * 4);
        }
      }
      _busy = false;
      sfx(Sfx.place, volume: .6);
      if (_best >= target) {
        after(.35, () => win(stars: _limit - _moves > _limit * .3 ? 3 : (_limit - _moves > _limit * .12 ? 2 : 1), note: 'You made ${_num(_best)}'));
      } else if (_moves >= _limit) {
        after(.5, () => lose('No moves left'));
      } else if (_bestChain([for (final c in _b) c!.e]).isEmpty) {
        final es = [for (final c in _b) c!.e]..shuffle(rng);
        for (final (i, x) in _b.indexed) x!..e = es[i]..pop = 0;
        host.toast('No links left, shuffled');
      }
      refresh();
    });
    refresh();
  }

  @override
  bool hint() {
    if (_busy) return false;
    final ch = _bestChain([for (final c in _b) c!.e]);
    if (ch.isEmpty) return false;
    _merge(ch);
    return true;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_saved == null || _busy || !ready) return;
          for (final (i, x) in _b.indexed) x!..e = _saved![i]..pop = 0;
          _saved = null;
          _moves--;
          _best = _b.map((c) => c!.e).reduce(max);
          sfx(Sfx.undo);
          refresh();
          wake();
        }, enabled: _saved != null),
        hintTool(),
      ];

  @override
  void update(double dt) {
    for (final t in _b) {
      if (t == null) continue;
      t.off = Offset(0, approach(t.off.dy, 0, dt, 13));
      t.pop = min(1, t.pop + dt / .28);
    }
  }

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    rr(c, g.rect.inflate(8), 22, alpha(const Color(0xFF253149), clamp01(time * 3)));
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(g.rect.inflate(8), const Radius.circular(22)));
    for (final (i, t) in _b.indexed) {
      if (t == null) continue;
      final e = time > 3 ? 1.0 : easeOut((time - .1 - (i % cols) * .05 - (rows - i ~/ cols) * .03) / .45);
      if (e <= 0) continue;
      final p = g.ofIndex(i).center + t.off - Offset(0, (1 - e) * size.height * .8);
      final on = _chain.contains(i);
      at(c, p, (on ? 1.07 : 1) * (t.pop < 1 ? .7 + .3 * backOut(t.pop) : 1), () {
        final r = Rect.fromCenter(center: Offset.zero, width: cell - 7, height: cell - 7);
        tile(c, r, cell * .2, _tone(t.e), depth: .1);
        if (on) rrStroke(c, r.deflate(1.5), cell * .19, Colors.white, 4);
        final s = _num(t.e);
        text(c, s, Offset(0, -cell * .03), cell * (s.length > 3 ? .3 : .42), Colors.white);
      });
    }
    c.restore();
    if (_chain.isNotEmpty) {
      final path = Path()..moveTo(g.ofIndex(_chain.first).center.dx, g.ofIndex(_chain.first).center.dy);
      for (final i in _chain.skip(1)) path.lineTo(g.ofIndex(i).center.dx, g.ofIndex(i).center.dy);
      path.lineTo(_finger.dx, _finger.dy);
      c.drawPath(path, stroke(alpha(Colors.white, .5), cell * .1));
      if (_chain.length > 1) {
        final e = _result(_chain.map((i) => _b[i]!.e));
        final p = Offset(g.ofIndex(_chain.last).center.dx.clamp(50, size.width - 50), max(30, g.ofIndex(_chain.last).center.dy - cell * 1.05));
        rr(c, Rect.fromCenter(center: p, width: 78, height: 42), 21, Colors.white);
        text(c, _num(e), p, 24, shade(_tone(e), -.15));
      }
    }
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .28;
  const v = [1, 1, 3, 4, 2, 2, 5, 6, 3];
  Offset p(int i) => Offset(s.width / 2 + (i % 3 - 1) * u, s.height / 2 + (i ~/ 3 - 1) * u);
  for (var i = 0; i < 9; i++) {
    tile(c, Rect.fromCenter(center: p(i), width: u * .92, height: u * .92), u * .2, _tone(v[i]), depth: .1);
    text(c, _num(v[i]), p(i), u * .42, Colors.white);
  }
  c.drawPath(Path()..addPolygon([p(0), p(1), p(5), p(4)], false), stroke(alpha(Colors.white, .6), u * .12));
}
