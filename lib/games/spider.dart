import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/court.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/spider.dart';

const spiderDef = GameDef(
  id: 'spider',
  title: 'Spider Solitaire',
  color: Color(0xFF1E7A4C),
  card: Color(0xFF13863B),
  ink: Color(0xFF05401A),
  goal: 'Build full runs from King to Ace',
  howTo: [
    'Place a card on any card that is one higher. Tap a card for the best move, or drag it.',
    'Cards of the same suit in order move together.',
    'A full run from King to Ace of one suit leaves the table. No moves left? Tap the pile to deal new cards.',
  ],
  create: SpiderGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
);

class _Card {
  _Card(this.rank, this.suit);
  final int rank, suit; // 1..13, 0..3
  bool up = false;
  Offset p = Offset.zero;
  double flip = 0, delay = 0;
  bool gone = false;
}

class SpiderGame extends MiniGame {
  late int _sets, _n;
  late List<List<_Card>> _cols;
  final _stock = <_Card>[];
  final _done = <List<_Card>>[];
  final _undo = <String>[];
  late List<_Card> _all;
  late double cw, ch;
  int _moves = 0, _extra = 1;
  List<_Card> _drag = const [];
  Offset _grab = Offset.zero, _at0 = Offset.zero, _finger = Offset.zero;
  bool _moved = false;
  final _seen = <String>{};
  List<_Card> _glow = const [];
  double _glowAt = -9;

  @override
  Color get bg => const Color(0xFF17603C);

  @override
  void start() {
    final tier = (spec.t * 9.99).floor(), pool = SpiderTable.winnable[tier];
    final (sets, suits) = SpiderTable.tiers[tier];
    _sets = sets;
    final t = SpiderTable.deal(pool[rng.nextInt(pool.length)], sets, suits);
    _n = t.perDeal;
    _all = [];
    _Card card(int c) {
      final x = _Card(c % 13 + 1, c ~/ 13);
      _all.add(x);
      return x;
    }

    _stock.addAll(t.stock.map(card));
    _cols = [for (final c in t.cols) c.map(card).toList()];
    for (final c in _cols) c.last.up = true;
    for (final c in _all) c.flip = c.up ? 1 : 0;
  }

  @override
  void layout() {
    cw = min((size.width - 12) / _cols.length - 3, 58);
    ch = cw * 1.42;
    for (final (i, c) in _cols.indexed) for (var k = 0; k < c.length; k++) c[k].p = _slot(i, k);
    for (final c in _stock) c.p = _stockAt;
    for (final (i, d) in _done.indexed) for (final c in d) c.p = _doneAt(i);
  }

  Offset get _stockAt => Offset(size.width - cw * .7 - 8, ch / 2 + 6);
  Offset _doneAt(int i) => Offset(8 + cw / 2 + i * cw * .42, ch / 2 + 6);

  Offset _slot(int col, int k) {
    final gap = (size.width - 8) / _cols.length, c = _cols[col], top = ch * 1.5 + 26;
    // Long columns squeeze together so they always fit.
    double need(double a, double b) => c.take(max(0, c.length - 1)).fold(0.0, (s, x) => s + (x.up ? b : a));
    var a = ch * .15, b = ch * .3;
    final room = size.height - top - ch / 2 - 4, sum = need(a, b);
    if (sum > room) {
      a *= room / sum;
      b *= room / sum;
    }
    var y = top;
    for (var i = 0; i < k; i++) y += c[i].up ? b : a;
    return Offset(4 + gap * (col + .5), y);
  }

  @override
  List<Chip2> chips() => [Chip2('Runs', '${_done.length} / $_sets', color: Pal.sun), Chip2('Moves', '$_moves')];

  // ---- Rules ----

  /// First index of the run that can move together in column [i].
  int _runStart(int i) {
    final c = _cols[i];
    var k = c.length - 1;
    while (k > 0 && c[k - 1].up && c[k - 1].suit == c[k].suit && c[k - 1].rank == c[k].rank + 1) k--;
    return k;
  }

  bool _canDrop(_Card c, int to) => _cols[to].isEmpty || _cols[to].last.rank == c.rank + 1;

  String _save() => [
        for (final c in _cols) c.map((x) => '${_all.indexOf(x)}${x.up ? 'u' : 'd'}').join(','),
        _stock.map(_all.indexOf).join(','),
        _done.map((d) => d.map(_all.indexOf).join('.')).join(','),
      ].join('/');

  void _load(String s) {
    final p = s.split('/');
    _Card card(String x) => _all[int.parse(x)];
    for (var i = 0; i < _cols.length; i++) {
      _cols[i] = i >= p.length - 2 || p[i].isEmpty
          ? []
          : [for (final x in p[i].split(',')) card(x.substring(0, x.length - 1))..up = x.endsWith('u')];
    }
    _stock
      ..clear()
      ..addAll([for (final x in p[p.length - 2].split(',')) if (x.isNotEmpty) card(x)..up = false]);
    _done
      ..clear()
      ..addAll([for (final d in p.last.split(',')) if (d.isNotEmpty) [for (final x in d.split('.')) card(x)]]);
  }

  void _move(int from, int k, int to) {
    _undo.add(_save());
    final part = _cols[from].sublist(k);
    _cols[from].length = k;
    _cols[to].addAll(part);
    _moves++;
    sfx(Sfx.place);
    buzz();
    _settle(from);
    _settle(to);
  }

  void _settle(int i) {
    final c = _cols[i];
    if (c.isNotEmpty && !c.last.up) {
      c.last.up = true;
      sfx(Sfx.flip);
    }
    if (c.isNotEmpty && c.last.rank == 1) {
      final k = _runStart(i);
      if (c.length - k >= 13) {
        final run = c.sublist(c.length - 13);
        _runAt = time;
        after(.3, () {
          if (!c.contains(run.first)) return;
          c.length -= 13;
          _done.add(run);
          for (final (j, x) in run.reversed.indexed) x.delay = j * .045;
          fx.say('Full run!', Offset(size.width / 2, size.height * .4), Pal.sun, size: 36);
          sfx(Sfx.combo);
          buzz(2);
          for (var j = 0; j < 13; j++) after(j * .045 + .2, () => sfx(Sfx.merge(j ~/ 1.4)));
          _undo.clear();
          _settle(i);
          refresh();
          if (_done.length == _sets) after(1.2, () => win(stars: _moves < _sets * 32 ? 3 : (_moves < _sets * 48 ? 2 : 1), note: 'Finished in $_moves moves'));
        });
      }
    }
    refresh();
    wake(1.6);
  }

  void _deal() {
    if (_stock.isEmpty || !ready) return;
    _undo.add(_save());
    for (var i = 0; i < _n; i++) {
      final c = _stock.removeLast()
        ..up = true
        ..delay = i * .05;
      _cols[i].add(c);
      after(i * .05, () => sfx(Sfx.flip));
    }
    _moves++;
    _runAt = time + .3;
    after(.6, () {
      for (var i = 0; i < _cols.length; i++) _settle(i);
    });
    refresh();
    wake(2);
  }

  // ---- Input ----

  (int, int)? _pick(Offset p) {
    for (var i = 0; i < _cols.length; i++) {
      for (var k = _cols[i].length - 1; k >= 0; k--) {
        if (Rect.fromCenter(center: _slot(i, k), width: cw + 4, height: ch).contains(p)) return (i, k);
      }
    }
    return null;
  }

  @override
  void onDown(Offset p) {
    if ((p - _stockAt).dx.abs() < cw && p.dy < ch + 14) return _deal();
    final q = _pick(p);
    if (q == null) return;
    final (i, k) = q;
    if (k < _runStart(i) || !_cols[i][k].up) {
      sfx(Sfx.wrong, volume: .35);
      return;
    }
    _drag = _cols[i].sublist(k);
    _at0 = p;
    _finger = p;
    _grab = _slot(i, k) - p;
    _moved = false;
    sfx(Sfx.select);
  }

  @override
  void onMove(Offset p) {
    _finger = p;
    if ((p - _at0).distance > 9) _moved = true;
  }

  @override
  void onUp(Offset p) {
    if (_drag.isEmpty) return;
    final d = _drag;
    _drag = const [];
    final from = _cols.indexWhere((c) => c.contains(d.first)), k = _cols[from].indexOf(d.first);
    if (_moved) {
      final q = p + _grab, gap = (size.width - 8) / _cols.length;
      final to = ((q.dx - 4) / gap).floor().clamp(0, _cols.length - 1);
      for (final t in [to, if (q.dx > 4 + gap * (to + .5)) to + 1 else to - 1]) {
        if (t < 0 || t >= _cols.length || t == from || !_canDrop(d.first, t)) continue;
        return _move(from, k, t);
      }
      sfx(Sfx.undo, volume: .5);
      return;
    }
    var best = -1, bs = -1.0;
    for (var t = 0; t < _cols.length; t++) {
      if (t == from || !_canDrop(d.first, t)) continue;
      if (_cols[t].isEmpty && k == 0) continue;
      final s = _cols[t].isEmpty ? 0.0 : (_cols[t].last.suit == d.first.suit ? 100 : 10) + (_cols[t].length - _runStart(t)) * .1;
      if (s > bs) {
        bs = s;
        best = t;
      }
    }
    if (best < 0) {
      sfx(Sfx.wrong, volume: .5);
      return;
    }
    _move(from, k, best);
  }

  /// Steps of the last solution and the table they start from.
  List<(int, int, int)> _plan = const [];
  String _planKey = '';
  double _runAt = -9;

  SpiderTable _table() => SpiderTable(
        [for (final c in _cols) [for (final x in c) x.suit * 13 + x.rank - 1]],
        [for (final c in _cols) c.where((x) => !x.up).length],
        [for (final x in _stock) x.suit * 13 + x.rank - 1],
        _n,
      )..done = _done.length;

  @override
  bool hint() {
    if (_done.length == _sets || time - _runAt < .5) return false;
    final t = _table();
    if (_plan.isEmpty || t.key != _planKey) _plan = SpiderTable.solve(t, _sets, width: 14, maxSteps: 200) ?? const [];
    if (_plan.isNotEmpty) {
      final (a, k, b) = _plan.first;
      _plan = _plan.sublist(1);
      a < 0 ? t.dealRow() : t.move(a, k, b);
      _planKey = t.key;
      if (a < 0) {
        _deal();
      } else {
        _glow = _cols[a].sublist(k);
        _glowAt = time;
        _move(a, k, b);
      }
      return true;
    }
    // First only moves that clearly help, then anything new.
    final best = _search(0) ?? (_stock.isEmpty ? _search(-99) : null);
    if (best == null) {
      if (_stock.isEmpty) {
        host.toast('No good moves. Try undo or an extra column.');
        return false;
      }
      _deal();
      return true;
    }
    _glow = _cols[best.$1].sublist(best.$2);
    _glowAt = time;
    _move(best.$1, best.$2, best.$3);
    _seen.add(_save());
    return true;
  }

  (int, int, int)? _search(double bs) {
    (int, int, int)? best;
    for (var i = 0; i < _cols.length; i++) {
      if (_cols[i].isEmpty) continue;
      final lo = _runStart(i);
      for (var k = lo; k < _cols[i].length; k++) {
        final c = _cols[i][k];
        for (var t = 0; t < _cols.length; t++) {
          if (t == i || !_canDrop(c, t)) continue;
          final len = _cols[i].length - k, empty = _cols[t].isEmpty;
          if (empty && k == 0) continue;
          final same = !empty && _cols[t].last.suit == c.suit;
          final before = k > lo ? len + (k - lo) : len;
          final now = same ? len + _cols[t].length - _runStart(t) : len;
          var s = (now - before) * 4.0 + (same ? 6 : 0);
          if (k == lo) s += k == 0 ? 14 : (_cols[i][k - 1].up ? 1 : 11);
          if (empty) s -= 12;
          if (k > lo && !same) s -= 20;
          if (s <= bs) continue;
          final part = _cols[i].sublist(k);
          _cols[i].length = k;
          _cols[t].addAll(part);
          final key = _save();
          _cols[t].length -= part.length;
          _cols[i].addAll(part);
          if (_seen.contains(key)) continue;
          bs = s;
          best = (i, k, t);
        }
      }
    }
    return best;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_undo.isEmpty || !ready) return;
          _load(_undo.removeLast());
          _moves++;
          sfx(Sfx.undo);
          refresh();
          wake(1.5);
        }, enabled: _undo.isNotEmpty),
        hintTool(),
        Tool(Icons.add_rounded, 'Extra column', () {
          if (!ready) return;
          _extra--;
          _cols.add([]);
          _undo.clear();
          cw = min((size.width - 12) / _cols.length - 3, 58);
          ch = cw * 1.42;
          sfx(Sfx.star);
          refresh();
          wake(1.5);
        }, badge: '1', enabled: _extra > 0),
      ];

  @override
  void update(double dt) {
    void go(_Card c, Offset to, [double sp = 15]) {
      if (c.delay > 0) {
        c.delay -= dt;
        return;
      }
      c.p = approachO(c.p, to, dt, sp);
      c.flip = approach(c.flip, c.up ? 1 : 0, dt, 14);
    }

    final intro = time < 1.6;
    for (final (i, c) in _cols.indexed) {
      for (var k = 0; k < c.length; k++) {
        if (intro && time < .15 + k * .07 + i * .025) {
          c[k].p = _stockAt;
          c[k].flip = 0;
          continue;
        }
        final j = _drag.indexOf(c[k]);
        go(c[k], j >= 0 && _moved ? _finger + _grab + Offset(0, j * ch * .3) : _slot(i, k), j >= 0 ? 45 : 15);
      }
    }
    for (final c in _stock) go(c, _stockAt);
    for (final (i, d) in _done.indexed) for (final c in d) go(c, _doneAt(i), 10);
  }

  @override
  double get introLength => 1.2;

  @override
  void paint(Canvas c) {
    final k0 = appear(0);
    for (var i = 0; i < _sets; i++) {
      at(c, _doneAt(i), k0, () => rrStroke(c, Rect.fromCenter(center: Offset.zero, width: cw, height: ch), cw * .12, alpha(Colors.white, .22), 1.5));
    }
    for (var i = 0; i < _cols.length; i++) {
      final s = Offset(4 + (size.width - 8) / _cols.length * (i + .5), ch * 1.5 + 26);
      at(c, s, appear(i), () => rr(c, Rect.fromCenter(center: Offset.zero, width: cw, height: ch), cw * .12, alpha(Colors.black, .16)));
    }
    for (final d in _done) {
      for (final x in d.reversed) _draw(c, x);
    }
    final deals = (_stock.length / _n).ceil();
    for (var i = 0; i < deals; i++) {
      at(c, _stockAt - Offset(i * cw * .16, 0), k0, () => _back(c, cw, ch));
    }
    for (final col in _cols) for (final x in col) if (!_drag.contains(x) && !(_glow.contains(x) && time - _glowAt < .5)) _draw(c, x);
    if (time - _glowAt < .5) for (final x in _glow) _draw(c, x, glow: true);
    for (final x in _drag) _draw(c, x, glow: true);
  }

  void _draw(Canvas c, _Card x, {bool glow = false}) => at(c, x.p, 1, () {
        c.scale(max(.05, (x.flip * 2 - 1).abs()), 1);
        x.flip > .5 ? _face(c, cw, ch, x.rank, x.suit, glow: glow) : _back(c, cw, ch);
      });
}

void _suit(Canvas c, Offset p, double r, int s, [Color? tint]) {
  final col = tint ?? (s.isEven ? const Color(0xFF26294A) : const Color(0xFFE03E52));
  switch (s) {
    case 1:
      c.drawPath(heartPath(p, r), fill(col));
    case 3:
      c.drawPath(polygon([p + Offset(0, -r), p + Offset(r * .8, 0), p + Offset(0, r), p + Offset(-r * .8, 0)]), fill(col));
    default:
      c.drawPath(polygon([p + Offset(0, r * .1), p + Offset(r * .42, r), p + Offset(-r * .42, r)]), fill(col));
      if (s == 0) {
        c.save();
        c.translate(p.dx, p.dy - r * .08);
        c.scale(1, -1);
        c.drawPath(heartPath(Offset.zero, r * .92), fill(col));
        c.restore();
      } else {
        for (final o in [Offset(0, -r * .48), Offset(-r * .48, r * .18), Offset(r * .48, r * .18)]) c.drawCircle(p + o, r * .46, fill(col));
      }
  }
}

void _face(Canvas c, double w, double h, int rank, int suit, {bool glow = false}) {
  final r = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  if (!flatArt) rr(c, r.translate(0, 1.5), w * .12, const Color(0x55000000));
  rr(c, r, w * .12, glow ? const Color(0xFFFFF3C4) : Colors.white);
  rrStroke(c, r.deflate(.4), w * .12, glow ? Pal.sun : const Color(0xFFC9CFDD), glow ? 2 : .8);
  final col = suit.isEven ? const Color(0xFF26294A) : const Color(0xFFE03E52);
  final s = const ['', 'A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K'][rank];
  text(c, s, Offset(-w * (rank == 10 ? .21 : .27), -h * .36), w * .42, col);
  _suit(c, Offset(w * .28, -h * .36), w * .135, suit);
  if (rank > 10) {
    final pw = w * .78, ph = pw * 1.17;
    court(c, Rect.fromLTWH(-pw / 2, h / 2 - ph - w * .07, pw, ph), rank, suit, _suit);
  } else {
    _suit(c, Offset(0, h * .15), w * .27, suit);
  }
}

void _back(Canvas c, double w, double h) {
  final r = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  if (!flatArt) rr(c, r.translate(0, 1.5), w * .12, const Color(0x55000000));
  rr(c, r, w * .12, Colors.white);
  rr(c, r.deflate(w * .06), w * .08, const Color(0xFF5B5BF0));
  c.drawPath(starPath(Offset.zero, w * .24), fill(alpha(Colors.white, .85)));
  rrStroke(c, r.deflate(w * .13), w * .05, alpha(Colors.white, .5), 1);
}

/// The table itself, close up: the places for full runs and the columns below.
void _thumb(Canvas c, Size s) {
  flatArt = false; // This picture is the game itself, shadows included.
  final k = min(s.width, s.height * 1.15), w = k * .31, h = w * 1.42, step = w * 1.13;
  c.translate(s.width / 2 - k * .31, k * .33);
  c.rotate(-.12);
  // Enough places and columns to reach the right edge of a wide picture.
  final more = ((s.width / 2 + k * .3) / step).ceil() + 1;
  void card(double x, double y, int rank, int suit) => at(c, Offset(x * step, y), 1, () => rank == 0 ? _back(c, w, h) : _face(c, w, h, rank, suit));
  if (artFront) {
    if (artSplit) {
      c.translate(-w * .17, -w * .05);
      c.scale(1.12);
    }
    card(0, 0, 13, 1);
    if (artSplit) return;
  }
  for (var i = 1; i < more; i++) {
    at(c, Offset(i * step, 0), 1, () {
      final r = Rect.fromCenter(center: Offset.zero, width: w, height: h);
      rr(c, r, w * .12, const Color(0x2E00230C));
      rrStroke(c, r.deflate(w * .02), w * .1, const Color(0x4D00230C), w * .04);
      _suit(c, Offset.zero, w * .27, const [1, 0, 3, 2][i % 4], const Color(0x4D00230C));
    });
  }
  // Columns from top to bottom as (rank, suit); rank 0 is a card face down.
  const cols = [
    [(5, 1), (4, 1)], [(0, 0), (12, 0)], [(0, 0), (0, 0), (9, 1), (8, 1)], [(0, 0), (11, 1)], [(7, 0), (6, 0)], [(0, 0), (0, 0), (13, 0)], [(10, 1), (9, 1)], //
  ];
  for (var i = 0; i < more; i++) {
    var y = h * 1.08;
    for (final (rank, suit) in cols[i % cols.length]) {
      card(i.toDouble(), y, rank, suit);
      y += h * (rank == 0 ? .13 : .3);
    }
  }
}
