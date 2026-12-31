import 'dart:math';
import 'package:flutter/material.dart';
import '../core/art.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const tilesDef = GameDef(
  id: 'tiles',
  title: 'Tile Trio',
  color: Color(0xFF9C5B36),
  card: Color(0xFF703C27),
  ink: Color(0xFFFEC279),
  goal: 'Match three of a kind until the table is empty',
  howTo: [
    'Tap a tile that nothing covers to move it to the tray.',
    'Three equal tiles in the tray disappear.',
    'The tray holds seven tiles. When it is full, the round is over.',
  ],
  create: TilesGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
);

/// Deep, calm backgrounds on which the white tiles stand out. Each one stays
/// for [_groundLevels] levels.
const _groundLevels = 5;
const _grounds = [
  Color(0xFF703C27), Color(0xFF1F5A66), Color(0xFF5C3170), Color(0xFF2E6140), Color(0xFF7B2B45), //
  Color(0xFF2F4583), Color(0xFF6B5520), Color(0xFF4A3A8C), Color(0xFF1B6A5B), Color(0xFF41505F),
];

class _Tile {
  _Tile(this.x, this.y, this.z);
  final double x, y; // in half tiles
  final int z;
  int kind = 0;
  Offset p = Offset.zero;
  double shade = 0, scale = 1, goneAt = -1;
  bool inTray = false;
}

class TilesGame extends MiniGame {
  static const slots = 7;
  final _all = <_Tile>[];
  final _tray = <_Tile>[];
  final _undo = <_Tile>[];
  late double u, tw; // half tile, tray tile
  Offset _o = Offset.zero;
  late Rect _trayRect;
  int _maxX = 0, _maxY = 0, _hintsUsed = 0;

  @override
  Color get bg => _ground;
  Color _ground = _grounds.first;

  @override
  void start() {
    // Each difficulty begins with a color of its own.
    _ground = _grounds[((spec.level - 1) ~/ _groundLevels + spec.diff.index * 3) % _grounds.length];
    final layers = spec.lerpInt(2, 6), kinds = spec.lerpInt(4, 14);
    final cols = spec.lerpInt(4, 7), rows = spec.lerpInt(4, 8);
    _maxX = cols * 2;
    _maxY = rows * 2;
    final style = rng.nextInt(3);
    for (var z = 0; z < layers; z++) {
      final off = z.isOdd ? 1 : 0;
      final w = cols - (z.isOdd ? 1 : 0), h = rows - (z.isOdd ? 1 : 0);
      final keep = 1 - z * .09;
      final half = <(int, int)>[];
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < (w + 1) ~/ 2; x++) {
          final dx = (x - (w - 1) / 2).abs() / (w / 2), dy = (y - (h - 1) / 2).abs() / (h / 2);
          final d = switch (style) { 0 => max(dx, dy), 1 => (dx + dy) * .75, _ => sqrt(dx * dx + dy * dy) * .95 };
          if (d <= keep && rng.nextDouble() < .8) half.add((x, y));
        }
      }
      for (final (x, y) in half) {
        _all.add(_Tile((x * 2 + off).toDouble(), (y * 2 + off).toDouble(), z));
        if (w - 1 - x != x) _all.add(_Tile(((w - 1 - x) * 2 + off).toDouble(), (y * 2 + off).toDouble(), z));
      }
    }
    while (_all.length % 3 != 0 || _all.length > 150) _all.removeAt(rng.nextInt(_all.length));
    // Hand out kinds along a real removal order, so the table can be cleared.
    final left = [..._all];
    var k = rng.nextInt(kinds);
    while (left.isNotEmpty) {
      for (var i = 0; i < 3; i++) {
        final free = left.where((t) => !left.any((o) => _covers(o, t))).toList();
        final t = free[rng.nextInt(free.length)];
        t.kind = k;
        left.remove(t);
      }
      k = (k + 1 + rng.nextInt(kinds - 1)) % kinds;
    }
    final names = List.generate(fruitCount, (i) => i)..shuffle(rng);
    for (final t in _all) t.kind = names[t.kind];
    _all.sort((a, b) => a.z != b.z ? a.z - b.z : (a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x)));
  }

  bool _covers(_Tile o, _Tile t) => o.z > t.z && (o.x - t.x).abs() < 2 && (o.y - t.y).abs() < 2;
  Iterable<_Tile> get _table => _all.where((t) => !t.inTray && t.goneAt < 0);
  bool _free(_Tile t) => !_table.any((o) => _covers(o, t));

  @override
  void layout() {
    tw = min((size.width - 44) / slots, 52);
    final trayH = tw * 1.12 + 18;
    u = min((size.width - 28) / _maxX, (size.height - trayH - 40) / _maxY);
    u = min(u, 34);
    _o = Offset((size.width - u * _maxX) / 2, (size.height - trayH - 20 - u * _maxY) / 2);
    _trayRect = Rect.fromCenter(center: Offset(size.width / 2, size.height - trayH / 2 - 6), width: tw * slots + 20, height: trayH);
    for (final t in _table) t.p = _home(t);
    for (final (i, t) in _tray.indexed) t.p = _slot(i);
  }

  Offset _home(_Tile t) => _o + Offset((t.x + 1) * u, (t.y + 1) * u);
  Offset _slot(int i) => Offset(_trayRect.left + 10 + (i + .5) * tw, _trayRect.center.dy);

  @override
  List<Chip2> chips() => [Chip2('Tiles left', '${_table.length + _tray.length}', color: Pal.sun)];

  @override
  void onDown(Offset p) {
    for (final t in _table.toList().reversed) {
      if (!Rect.fromCenter(center: _home(t), width: u * 2, height: u * 2).contains(p)) continue;
      if (_free(t)) {
        _take(t);
      } else {
        sfx(Sfx.wrong, volume: .35);
      }
      return;
    }
  }

  void _take(_Tile t) {
    if (_tray.length >= slots) return;
    var i = _tray.lastIndexWhere((o) => o.kind == t.kind) + 1;
    if (i == 0) i = _tray.length;
    t.inTray = true;
    _tray.insert(i, t);
    _undo.add(t);
    sfx(Sfx.pop);
    buzz();
    final trio = _tray.where((o) => o.kind == t.kind).toList();
    if (trio.length == 3) {
      _undo.removeWhere(trio.contains);
      after(.26, () {
        for (final o in trio) {
          o.goneAt = time;
          fx.burst(o.p, vividFruitColors[o.kind], n: 8, speed: 140);
        }
        _tray.removeWhere(trio.contains);
        sfx(Sfx.clear);
        buzz(1);
        refresh();
        if (_table.isEmpty && _tray.isEmpty) after(.4, () => win(stars: max(1, 3 - _hintsUsed ~/ 2), note: 'The table is empty'));
      });
    } else if (_tray.length >= slots) {
      after(.5, () => lose('The tray is full'));
    }
    refresh();
  }

  @override
  bool hint() {
    // Finish the best started group, digging tiles out if needed.
    final count = <int, int>{};
    for (final t in _tray) count[t.kind] = (count[t.kind] ?? 0) + 1;
    if (count.values.any((v) => v >= 3)) return false;
    final kinds = {for (final t in _table) t.kind}.toList()
      ..sort((a, b) {
        final d = (count[b] ?? 0) - (count[a] ?? 0);
        return d != 0 ? d : _dig(a) - _dig(b);
      });
    if (kinds.isEmpty) return false;
    final k = kinds.first;
    final need = 3 - (count[k] ?? 0);
    final pick = _table.where((t) => t.kind == k).toList()..sort((a, b) => _over(a) - _over(b));
    if (pick.length < need) return false;
    for (final t in pick.take(need)) {
      t.inTray = true;
      var i = _tray.lastIndexWhere((o) => o.kind == t.kind) + 1;
      if (i == 0) i = _tray.length;
      _tray.insert(i, t);
    }
    _hintsUsed++;
    final trio = _tray.where((o) => o.kind == k).toList();
    _undo.removeWhere(trio.contains);
    after(.45, () {
      for (final o in trio) {
        o.goneAt = time;
        fx.burst(o.p, vividFruitColors[o.kind], n: 8, speed: 140);
      }
      _tray.removeWhere(trio.contains);
      sfx(Sfx.clear);
      refresh();
      if (_table.isEmpty && _tray.isEmpty) after(.4, () => win(stars: max(1, 3 - _hintsUsed ~/ 2), note: 'The table is empty'));
    });
    return true;
  }

  int _over(_Tile t) => _table.where((o) => _covers(o, t)).length;
  int _dig(int k) => (_table.where((t) => t.kind == k).map(_over).toList()..sort()).take(3).fold(0, (a, b) => a + b);

  int _shuffles = 1;

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_undo.isEmpty || !ready) return;
          final t = _undo.removeLast();
          _tray.remove(t);
          t.inTray = false;
          sfx(Sfx.undo);
          refresh();
          wake();
        }, enabled: _undo.isNotEmpty),
        hintTool(label: 'Match'),
        Tool(Icons.shuffle_rounded, 'Shuffle', () {
          if (!ready) return;
          _shuffles--;
          final t = _table.toList(), k = [for (final x in t) x.kind]..shuffle();
          for (final (i, x) in t.indexed) {
            x.kind = k[i];
            x.scale = 0;
          }
          sfx(Sfx.whoosh);
          refresh();
          wake();
        }, badge: '1', enabled: _shuffles > 0),
      ];

  @override
  void update(double dt) {
    for (final t in _table) {
      t.p = approachO(t.p, _home(t), dt, 16);
      t.shade = approach(t.shade, _free(t) ? 0 : 1, dt, 10);
      t.scale = approach(t.scale, 1, dt, 12);
    }
    for (final (i, t) in _tray.indexed) {
      t.p = approachO(t.p, _slot(i), dt, 17);
      t.shade = 0;
      t.scale = approach(t.scale, tw / (u * 2) * .96, dt, 14);
    }
  }

  @override
  void paint(Canvas c) {
    final k0 = appear(0);
    if (k0 > 0) {
      at(c, _trayRect.center, k0, () {
        final r = _trayRect.shift(-_trayRect.center);
        rr(c, r, 12, const Color(0x3D000000));
        for (var i = 0; i < slots; i++) {
          rr(c, Rect.fromCenter(center: Offset(r.left + 10 + (i + .5) * tw, 0), width: tw - 5, height: tw - 3), 7, const Color(0x2BFFFFFF));
        }
      });
      if (_tray.length == slots - 1) rrStroke(c, _trayRect, 12, alpha(Pal.coral, .5 + .5 * sin(time * 6)), 3);
    }
    for (final (i, t) in _all.indexed) {
      if (t.goneAt >= 0) {
        final a = (time - t.goneAt) / .22;
        if (a < 1) _draw(c, t, t.p, t.scale * (1 + a * .3) * (1 - a));
        continue;
      }
      if (t.inTray) continue;
      final e = time > 3 ? 1.0 : easeOut((time - .1 - t.z * .14 - (i % 9) * .02) / .32);
      if (e <= 0) continue;
      _draw(c, t, t.p - Offset(0, (1 - e) * 240), t.scale);
    }
    for (final t in _tray) _draw(c, t, t.p, t.scale);
  }

  void _draw(Canvas c, _Tile t, Offset p, double s) {
    if (s <= 0) return;
    at(c, p, s, () => _tile(c, u * 2 - 1.5, t.kind, t.shade));
  }
}

/// How strong the black of the edge is on the white tile, 0 to 1.
const _edge = .22;

/// A white tile with a see-through black edge on all four sides that melts into
/// the face.
void _block(Canvas c, Rect r) {
  final w = r.width;
  rr(c, r, w * .2, Colors.white);
  rr(c, r, w * .2, alpha(Colors.black, _edge));
  c.drawRRect(
      RRect.fromRectAndRadius(r.deflate(w * .1), Radius.circular(w * .13)),
      Paint()
        ..color = Colors.white
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .034));
}

/// A whole tile of width [w] around the origin, darkened by [cover] while
/// others lie on it.
void _tile(Canvas c, double w, int kind, double cover) {
  final r = Rect.fromCenter(center: Offset.zero, width: w, height: w);
  rr(c, r.translate(0, w * .05), w * .2, const Color(0x55000000));
  _block(c, r);
  fruit(c, Offset.zero, w * .29, kind, vivid: true);
  if (cover > .02) rr(c, r, w * .2, alpha(Colors.black, .4 * cover));
}

/// The table itself, close up: a row of bright tiles on top of covered ones.
void _thumb(Canvas c, Size s) {
  flatArt = false; // This picture is the game itself, shading included.
  final k = min(s.width, s.height * 1.15), w = k * .305;
  c.translate(s.width / 2, k * .265);
  c.rotate(s.width > k * 1.5 ? -.05 : -.1);
  void put(double x, double y, int kind, double cover) => at(c, Offset(x * w * 1.02, y * w * 1.02), 1, () => _tile(c, w, kind, cover));
  // Enough covered tiles to reach the edges of a wide picture too.
  final side = (s.width / 2 / w).ceil() + 1;
  const back = [8, 3, 12, 7, 5, 1, 11];
  if (artBack) {
    for (var y = 0; y <= 2; y++) {
      for (var x = -side; x <= side; x++) put(x.toDouble(), y.toDouble(), back[(x * 3 + y * 5 + 700) % back.length], 1);
    }
  }
  if (!artFront) return;
  if (artSplit) {
    c.translate(0, -w * .16);
    c.scale(1.14);
  }
  put(-.5, .5, 14, 0);
  put(.5, .5, 7, 0);
  put(-1, 1.5, 0, 0);
  put(0, 1.5, 9, 0);
  put(1, 1.5, 4, 0);
}
