import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const mergeDef = GameDef(
  id: 'merge',
  title: 'Number Connect',
  color: Color(0xFFEF7D3A),
  card: Color(0xFF315973),
  ink: Color(0xFFFFBE30),
  goal: 'Link numbers and beat your best score',
  howTo: [
    'Start on two equal neighbors and drag. Diagonals count too.',
    'After the first two, go on with the same number or the next double.',
    'The chain melts into one bigger number, and its value is added to your score.',
    'The game goes on until nothing can be linked any more.',
  ],
  create: MergeGame.new,
  thumb: _thumb,
  wide: true,
  endless: true,
  pointsPerCoin: 200,
);

Color _tone(int e) => const [
      Color(0xFFFF7878), Color(0xFFA977F4), Color(0xFFFFC702), Color(0xFF82CB64), Color(0xFF63C6FF), Color(0xFFFFB279), //
      Color(0xFF578CDC), Color(0xFFFF8FC4), Color(0xFF45CFB6), Color(0xFFFF9145), Color(0xFFCF7BE6), Color(0xFFE86A86),
    ][(e - 1) % 12];

String _num(int e) => e < 14 ? '${1 << e}' : '${(1 << e) ~/ 1024}K';

class _C {
  _C(this.e);
  int e; // exponent
  Offset off = Offset.zero;
  double pop = 1;
}

class MergeGame extends MiniGame {
  static const cols = 5;
  int rows = 7;
  late List<_C?> _b;
  late Grid g;
  int _score = 0, _moves = 0, _best = 0, _undos = 3, _savedScore = 0;
  bool _rescue = true;
  final _chain = <int>[];
  List<int>? _saved;
  bool _busy = false;

  @override
  Color get bg => const Color(0xFF315973);

  @override
  void start() {
    rows = spec.diff.index < 2 ? 7 : 6;
    _b = [for (var i = 0; i < cols * rows; i++) _C(_fresh())];
    _best = _b.map((c) => c!.e).reduce(max);
    if (_bestChain([for (final c in _b) c!.e]).isEmpty) start();
  }

  /// New numbers. With time bigger ones turn up as well, so links get rare.
  int _fresh() {
    final d = spec.diff.index, kinds = const [5, 6, 6, 7][d] + _moves / const [45, 30, 28, 20][d];
    return 1 + (min(16, kinds) * pow(rng.nextDouble(), 1.35)).floor();
  }

  static int _result(Iterable<int> es) {
    final sum = es.fold(0, (a, e) => a + (1 << e));
    var r = 0;
    while ((1 << r) < sum) r++;
    return r;
  }

  Iterable<int> _near(int i) sync* {
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final x = i % cols + dx, y = i ~/ cols + dy;
        if ((dx != 0 || dy != 0) && x >= 0 && y >= 0 && x < cols && y < rows) yield y * cols + x;
      }
    }
  }

  List<int> _bestChain(List<int> s) {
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
  void layout() => g = Grid.fit(size, cols, rows, pad: 10, maxCell: 96);

  @override
  int get softScore => _score;

  @override
  List<Chip2> chips() => [Chip2('Score', '$_score', color: Pal.sun), Chip2('Best tile', _num(_best))];

  bool _ok(int i) {
    if (_chain.isEmpty) return true;
    if (_chain.contains(i) || !_near(_chain.last).contains(i)) return false;
    final a = _b[_chain.last]!.e, e = _b[i]!.e;
    return e == a || (_chain.length > 1 && e == a + 1);
  }

  @override
  void onDown(Offset p) {
    final i = g.hit(p);
    if (i < 0 || _busy) return;
    _chain.add(i);
    sfx(Sfx.merge0);
    buzz();
  }

  @override
  void onMove(Offset p) {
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
    _savedScore = _score;
    final e = _result(ch.map((i) => _b[i]!.e)), last = ch.last, p = g.ofIndex(last).center;
    for (final i in ch) {
      if (i != last) fx.burst(g.ofIndex(i).center, _tone(_b[i]!.e), n: 6, speed: 120);
      if (i != last) _b[i] = null;
    }
    _b[last]!
      ..e = e
      ..pop = 0;
    _moves++;
    _score += 1 << e;
    host.submitBest(_score);
    final record = e > _best && e > 6;
    _best = max(_best, e);
    fx.burst(p, _tone(e), n: 12, stars: ch.length > 4);
    final over = Offset(p.dx.clamp(90, size.width - 90), p.dy - g.cell * .6);
    fx.say(record ? '${_num(e)}!' : '+${1 << e}', over, record ? Pal.sun : Colors.white, size: record ? 40 : 26);
    if (record) fx.burst(p, Pal.sun, n: 20, speed: 260, stars: true);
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
          _b[y * cols + c] = _C(_fresh())..off = Offset(0, -(w + 1.6) * g.cell - k * 4);
        }
      }
      _busy = false;
      sfx(Sfx.place, volume: .6);
      if (_bestChain([for (final c in _b) c!.e]).isEmpty) _stuck();
      refresh();
    });
    refresh();
  }

  /// Nothing can be linked: the board is mixed once, the next time it is over.
  void _stuck() {
    final es = [for (final c in _b) c!.e];
    for (var i = 0; i < 60 && _rescue; i++) {
      es.shuffle(rng);
      if (_bestChain(es).isEmpty) continue;
      _rescue = false;
      _saved = null;
      for (final (k, x) in _b.indexed) x!..e = es[k]..pop = 0;
      sfx(Sfx.whoosh);
      host.toast('No links left. One free shuffle!');
      return;
    }
    after(.5, () => lose('Biggest number ${_num(_best)}'));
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
          if (_saved == null || _busy || !ready || _undos == 0) return;
          for (final (i, x) in _b.indexed) x!..e = _saved![i]..pop = 0;
          _saved = null;
          _moves--;
          _score = _savedScore;
          _undos--;
          _best = _b.map((c) => c!.e).reduce(max);
          sfx(Sfx.undo);
          refresh();
          wake();
        }, badge: '$_undos', enabled: _saved != null && _undos > 0),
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
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(g.rect.inflate(8), const Radius.circular(22)));
    _links(c, [for (final i in _chain) g.ofIndex(i).center], cell);
    for (final (i, t) in _b.indexed) {
      if (t == null) continue;
      final e = time > 3 ? 1.0 : easeOut((time - .1 - (i % cols) * .05 - (rows - i ~/ cols) * .03) / .45);
      if (e <= 0) continue;
      final p = g.ofIndex(i).center + t.off - Offset(0, (1 - e) * size.height * .8);
      final on = _chain.contains(i);
      at(c, p, (on ? _picked : 1) * (t.pop < 1 ? .7 + .3 * backOut(t.pop) : 1), () {
        _box(c, cell * .917, t.e, on: on);
        _label(c, cell * .917, t.e);
      });
    }
    c.restore();
  }
}

/// A tile in the chain is a little smaller, so that the links beside it show.
const _picked = .94;

/// The links of a chain. They lie under the tiles and only show between them,
/// from side to side, so nothing covers a number.
void _links(Canvas c, List<Offset> way, double cell) {
  if (way.length < 2) return;
  c.drawPath(Path()..addPolygon(way, false), stroke(Colors.white, cell * .3)..strokeJoin = StrokeJoin.round);
}

/// A tile of width [w] around the origin: a flat face over a lip at the bottom.
void _box(Canvas c, double w, int e, {bool on = false}) {
  final r = Rect.fromCenter(center: Offset.zero, width: w, height: w), col = _tone(e), round = w * .1;
  rr(c, r, round, Color.lerp(col, Colors.black, .085)!);
  c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(r.left, r.top, r.right, r.bottom - w * .07), Radius.circular(round)), fill(col));
  if (on) rrStroke(c, r.deflate(w * .02), round, Colors.white, w * .06);
}

void _label(Canvas c, double w, int e) {
  final s = _num(e), was = boldArt;
  boldArt = true; // The thickest digits, in the game as well.
  text(c, s, Offset(0, -w * .03), w * const [.58, .55, .43, .33, .27][min(4, s.length - 1)], const Color(0xFF434A54));
  boldArt = was;
}

/// The board itself, close up, with a chain that is being drawn.
void _thumb(Canvas c, Size s) {
  final k = min(s.width, s.height * 1.15), u = k * .29;
  c.translate(s.width / 2 - k * .44, k * .17);
  c.rotate(-.1);
  final cols = max(4, ((s.width / 2 + k * .44) / u).ceil() + 1);
  const v = [
    [1, 1, 5, 7, 3, 1, 4], [6, 3, 2, 4, 6, 2, 5], [4, 7, 3, 1, 5, 7, 3], [2, 5, 6, 2, 4, 1, 6], //
  ];
  const chain = [(0, 0), (1, 0), (2, 1), (2, 2)];
  Offset p(int x, int y) => Offset((x + .5) * u, (y + .5) * u);
  _links(c, [for (final (x, y) in chain) p(x, y)], u);
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < cols; x++) {
      final e = v[y][x % 7], on = chain.contains((x, y));
      at(c, p(x, y), on ? _picked : 1, () {
        _box(c, u * .917, e, on: on);
        _label(c, u * .917, e);
      });
    }
  }
}
