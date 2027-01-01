import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/zoo.dart';

const landDef = GameDef(
  id: 'land',
  title: 'Land Grab',
  color: Color(0xFF12A58B),
  card: Color(0xFFB9F0DC),
  ink: Color(0xFF0B5C4C),
  goal: 'Draw a loop and bring it home to make your land bigger',
  howTo: [
    'Drag anywhere to steer. You never stop moving.',
    'Leave your land, draw a loop and come back: everything inside it is yours, even the land of others.',
    'Your line is weak while you are outside. If someone crosses it, you lose a life.',
    'Cross the line of another animal and you get all of its land.',
  ],
  create: LandGame.new,
  thumb: _thumb,
  pops: true,
  wide: true,
  endless: true,
  pointsPerCoin: 60,
);

const _mine = Color(0xFF7A4DE3);

/// Everybody looks different: color, animal and name.
const _looks = [
  (Color(0xFFFF7A1A), 0, 'Mango'), (Color(0xFF22A7F2), 2, 'Waffle'), (Color(0xFF1FC47A), 3, 'Maple'), (Color(0xFFF2457B), 4, 'Mochi'), //
  (Color(0xFFFFB81C), 5, 'Pepper'), (Color(0xFF9A5B3C), 6, 'Biscuit'), (Color(0xFF2456D6), 7, 'Ziggy'), (Color(0xFFC13BC4), 8, 'Jelly'), //
  (Color(0xFF7CB518), 9, 'Olive'), (Color(0xFFE5383B), 10, 'Ketchup'), (Color(0xFF0FB5AE), 11, 'Pickle'), (Color(0xFFF4694C), 0, 'Tofu'), //
  (Color(0xFFFF9EBB), 2, 'Peach'), (Color(0xFF3D8C5A), 3, 'Basil'), (Color(0xFFB08900), 5, 'Nacho'), (Color(0xFF6FC3FF), 6, 'Bubble'), //
];

class _Player {
  _Player(this.id, this.color, this.kind, this.name, this.head, this.dir) : want = dir;
  final int id;
  final Color color;
  final int kind;
  final String name;
  Offset head;
  double dir, want, safe = 1.5, think = 0, fast = 0;

  /// The way since leaving the own land, oldest point first.
  final trail = <Offset>[];
  Rect reach = Rect.zero; // Box around the trail.
  int cells = 0;

  /// The size when the table was last sorted, so that both always agree.
  int shown = 0;
  Path? land;

  /// The same land in few points, for the small map.
  Path small = Path();
  Rect bounds = Rect.zero;

  /// A point that is surely inside the own land.
  Offset anchor = Offset.zero;

  /// Where an animal played by the phone wants to go next.
  final plan = <Offset>[];
  bool dead = false;
  bool get out => trail.isNotEmpty;
}

/// Words on a colored plate, so that they can be read over every land.
class _Note {
  _Note(this.s, this.color, this.size);
  final String s;
  final Color color;
  final double size;
  double age = 0;
}

/// New land lights up for a moment.
class _Flash {
  _Flash(this.path, this.color);
  final Path path;
  final Color color;
  double age = 0;
}

class LandGame extends MiniGame {
  static const cell = 8.0, _free = 0, _wall = 255, _step = 6.0, _width = 15.0;

  late double _radius;
  late int _n; // The world is a square of n by n cells.
  late Uint8List _own;
  int _total = 1;
  late _Player _me;
  final _bots = <_Player>[];
  final _flashes = <_Flash>[];
  final _bolts = <Offset>[];

  /// What was won, above the head; then two places for news.
  final _notes = List<_Note?>.filled(3, null);
  late Path _shore;
  List<_Player> _rank = const [];
  Offset? _from;
  Offset _cam = Offset.zero;
  double _zoom = 1, _deadAt = -1, _next = 3, _auto = 0, _rankIn = 0;
  late int _lives, _maxL;
  int _score = 0, _cuts = 0;
  double _bestShare = 0;
  bool _wasFirst = false;

  @override
  Color get bg => const Color(0xFF8FD9C4);
  @override
  bool get realtime => true;
  @override
  bool get fullScreen => true;
  @override
  int get softScore => _score;
  @override
  int get lives => _lives;
  @override
  int get maxLives => _maxL;

  /// The run gets harder the longer it lasts, within what the mode allows.
  double get _heat => min(1, spec.t + min(.3, time / 500));
  int get _crowd => (8 + _heat * 6).round();
  double _share(_Player p) => p.cells / _total;
  String _percent(double v) => '${(v * 100).toStringAsFixed(v < .0995 ? 2 : 1)}%';

  // ---- The world ----

  /// Distance from the middle to the shore in direction [a].
  double _edge(double a) => _radius * (1 + .07 * sin(a * 3 + 1) + .045 * sin(a * 5 + 2.2) + .03 * cos(a * 8));
  bool _inside(Offset p, [double margin = 0]) => p.distance < _edge(p.direction) - margin;
  Offset _clampIn(Offset p, double margin) {
    final m = _edge(p.direction) - margin;
    return p.distance <= m ? p : Offset.fromDirection(p.direction, m);
  }

  int _at(Offset p) {
    final x = (p.dx / cell + _n / 2).floor(), y = (p.dy / cell + _n / 2).floor();
    return x < 0 || y < 0 || x >= _n || y >= _n ? -1 : y * _n + x;
  }

  Offset _centre(int i) => Offset((i % _n + .5 - _n / 2) * cell, (i ~/ _n + .5 - _n / 2) * cell);
  int _owner(Offset p) {
    final i = _at(p);
    return i < 0 ? _wall : _own[i];
  }

  _Player? _byId(int id) {
    if (id == _me.id) return _me;
    for (final b in _bots) if (b.id == id) return b;
    return null;
  }

  @override
  void start() {
    _radius = 820 + spec.t * 160;
    _n = (_radius * 2.4 / cell).ceil();
    _own = Uint8List(_n * _n);
    _total = 0;
    for (var i = 0; i < _own.length; i++) {
      if (_inside(_centre(i))) {
        _total++;
      } else {
        _own[i] = _wall;
      }
    }
    _shore = polygon([for (var i = 0; i < 180; i++) Offset.fromDirection(i * pi / 90, _edge(i * pi / 90))]);
    _lives = _maxL = 3 - spec.diff.index ~/ 2;
    _me = _Player(1, _mine, 1, 'You', Offset.zero, -pi / 2);
    _settle(_me, 64);
    for (var i = 0; i < _crowd; i++) _newBot(64 + rng.nextDouble() * (50 + 60 * _heat));
    for (var i = 0; i < 5; i++) _bolt();
    _order();
  }

  /// Gives [p] a round piece of land around its head.
  void _settle(_Player p, double r) {
    final lost = <int>{}, k = (r / cell).ceil() + 1, c = _at(p.head);
    for (var y = -k; y <= k; y++) {
      for (var x = -k; x <= k; x++) {
        final i = c + y * _n + x;
        if (i < 0 || i >= _own.length || _own[i] == _wall || (_centre(i) - p.head).distance > r) continue;
        if (_own[i] != _free) lost.add(_own[i]);
        _own[i] = p.id;
      }
    }
    _redraw({p.id, ...lost});
  }

  void _newBot([double r = 64]) {
    final used = {for (final b in _bots) b.name};
    final looks = [for (final l in _looks) if (!used.contains(l.$3)) l];
    if (looks.isEmpty) return;
    final at = _openPlace(r);
    if (at == null) return;
    var id = 2;
    while (_bots.any((b) => b.id == id)) id++;
    final (color, kind, name) = looks[rng.nextInt(looks.length)];
    final b = _Player(id, color, kind, name, at, rng.nextDouble() * 2 * pi);
    _bots.add(b);
    _settle(b, r);
  }

  /// A place with nobody's land or line near it, or null when the world is full.
  Offset? _openPlace(double r, {bool force = false}) {
    Offset? best;
    var most = -1;
    for (var k = 0; k < 60; k++) {
      final a = rng.nextDouble() * 2 * pi, p = Offset.fromDirection(a, (_edge(a) - r - 30) * sqrt(rng.nextDouble()));
      var open = 0;
      for (var ring = 0; ring < 4; ring++) {
        for (var i = 0; i < 12; i++) {
          if (_owner(p + Offset.fromDirection(i * pi / 6, (r + 34) * ring / 3)) == _free) open++;
        }
      }
      for (final o in [_me, ..._bots]) {
        if (!o.dead && (o.head - p).distance < r + 130) open -= 20;
      }
      if (open == 48) return p;
      if (open > most) {
        most = open;
        best = p;
      }
    }
    return force ? best : null;
  }

  void _bolt() {
    final a = rng.nextDouble() * 2 * pi;
    _bolts.add(Offset.fromDirection(a, (_edge(a) - 60) * sqrt(rng.nextDouble())));
  }

  /// Counts the land of [ids] again and builds its outline.
  void _redraw(Set<int> ids) {
    for (final id in ids) {
      final p = _byId(id) ?? (_bots.isNotEmpty && _bots.last.id == id ? _bots.last : null);
      if (p == null) continue;
      p.cells = 0;
      var near = 1e9;
      for (var i = 0; i < _own.length; i++) {
        if (_own[i] != id) continue;
        p.cells++;
        final d = (_centre(i) - p.anchor).distanceSquared;
        if (d < near) {
          near = d;
          _pick = i;
        }
      }
      if (p.cells == 0) {
        p.land = null;
        continue;
      }
      p.anchor = _centre(_pick);
      p.small = Path()..fillType = PathFillType.evenOdd;
      p.land = _outline((i) => _own[i] == id, small: p.small);
      p.bounds = p.land!.getBounds();
    }
  }

  int _pick = 0;

  /// The smooth outline of all cells that are [on]. Two neighbors get the very
  /// same line between them, so no gap shows.
  Path _outline(bool Function(int i) on, {Path? small}) {
    final v = _n + 1, next = <int, List<int>>{};
    void edge(int a, int b) => (next[a] ??= []).add(b);
    for (var y = 0; y < _n; y++) {
      for (var x = 0; x < _n; x++) {
        final i = y * _n + x;
        if (!on(i)) continue;
        final a = y * v + x;
        if (y == 0 || !on(i - _n)) edge(a, a + 1);
        if (x == _n - 1 || !on(i + 1)) edge(a + 1, a + v + 1);
        if (y == _n - 1 || !on(i + _n)) edge(a + v + 1, a + v);
        if (x == 0 || !on(i - 1)) edge(a + v, a);
      }
    }
    final path = Path()..fillType = PathFillType.evenOdd;
    while (next.isNotEmpty) {
      final first = next.keys.first, loop = <int>[];
      var at = first, from = -1;
      do {
        loop.add(at);
        final ways = next[at]!;
        var take = 0;
        if (ways.length > 1 && from >= 0) {
          // Where two corners touch, turn right, so the shapes stay apart.
          final d = at - from, right = d == 1 ? v : (d == v ? -1 : (d == -1 ? -v : 1));
          take = max(0, ways.indexOf(at + right));
        }
        final to = ways.removeAt(take);
        if (ways.isEmpty) next.remove(at);
        from = at;
        at = to;
      } while (at != first);
      var pts = [for (final p in loop) Offset((p % v - _n / 2) * cell, (p ~/ v - _n / 2) * cell)];
      final n = pts.length;
      for (var k = 0; k < 6; k++) {
        pts = [for (var i = 0; i < n; i++) (pts[(i + n - 1) % n] + pts[i] * 2 + pts[(i + 1) % n]) / 4];
      }
      if (small != null && n > 24) small.addPolygon([for (var i = 0; i < n; i += 5) pts[i]], true);
      // Every second point is enough. It is picked by its place in the world, so
      // that a neighbor keeps the same ones.
      pts = [for (var i = 0; i < n; i++) if ((loop[i] % v + loop[i] ~/ v).isEven) pts[i]];
      final m = pts.length, s = (pts[m - 1] + pts[0]) / 2;
      path.moveTo(s.dx, s.dy);
      for (var i = 0; i < m; i++) {
        final e = (pts[i] + pts[(i + 1) % m]) / 2;
        path.quadraticBezierTo(pts[i].dx, pts[i].dy, e.dx, e.dy);
      }
      path.close();
    }
    return path;
  }

  /// [p] came home: its line and everything inside become its land.
  void _close(_Player p) {
    final id = p.id, line = <int>{};
    for (final q in [...p.trail, p.head]) {
      for (final o in const [Offset.zero, Offset(5, 0), Offset(-5, 0), Offset(0, 5), Offset(0, -5)]) {
        final i = _at(q + o);
        if (i >= 0 && _own[i] != _wall) line.add(i);
      }
    }
    p.trail.clear();
    // Flood the world from its corner. What the water does not reach is inside.
    final wet = Uint8List(_own.length), todo = <int>[0];
    wet[0] = 1;
    while (todo.isNotEmpty) {
      final i = todo.removeLast(), x = i % _n;
      for (final j in [if (x > 0) i - 1, if (x < _n - 1) i + 1, i - _n, i + _n]) {
        if (j < 0 || j >= _own.length || wet[j] == 1 || _own[j] == id || line.contains(j)) continue;
        wet[j] = 1;
        todo.add(j);
      }
    }
    final won = Uint8List(_own.length), hit = <int>{id};
    var n = 0;
    for (var i = 0; i < _own.length; i++) {
      final o = _own[i];
      if (wet[i] == 1 || o == id || o == _wall) continue;
      if (o != _free) hit.add(o);
      _own[i] = id;
      won[i] = 1;
      n++;
    }
    if (n == 0) return;
    _redraw(hit);
    _flashes.add(_Flash(_outline((i) => won[i] == 1), p.color));
    if (p == _me) _gain(n);
    for (final h in hit) {
      final o = h == id ? null : _byId(h);
      if (o != null && o.cells == 0 && !o.dead) _die(o, p);
    }
  }

  void _gain(int n, {bool cut = false}) {
    final share = n / _total, pts = max(1, (share * 10000).round());
    _score += pts;
    _bestShare = max(_bestShare, _share(_me));
    host.submitBest(_score);
    if (share >= .0004) _notes[0] = _Note('+${_percent(share)}', shade(_mine, -.25), cut ? 24 : 17 + min(6, pts / 16));
    if (!cut) {
      fx.burst(_view(_me.head), _me.color, n: 12);
      sfx(pts > 60 ? Sfx.combo : Sfx.merge((pts / 8).round().clamp(0, 9)));
      buzz(pts > 60 ? 1 : 0);
    }
    refresh();
    if (_share(_me) > .9) lose('The whole world is yours!');
  }

  /// [p] is out. [by] gets its land.
  void _die(_Player p, _Player? by) {
    if (p.dead) return;
    p.dead = true;
    final seen = (Offset.zero & size).inflate(60), sp = _view(p.head);
    for (var i = 0; i < p.trail.length; i += 7) {
      final q = _view(p.trail[i]);
      if (seen.contains(q)) fx.burst(q, p.color, n: 3, speed: 120, size: 4);
    }
    if (seen.contains(sp)) {
      fx.burst(sp, p.color, n: 26, speed: 240, size: 6);
      fx.ring(sp, p.color, size: 60);
      if (p != _me) sfx(Sfx.shatter);
    }
    p.trail.clear();
    var n = 0;
    final won = Uint8List(_own.length), to = by == null || by.dead ? _free : by.id;
    for (var i = 0; i < _own.length; i++) {
      if (_own[i] != p.id) continue;
      _own[i] = to;
      won[i] = 1;
      n++;
    }
    p
      ..cells = 0
      ..land = null;
    if (n > 0 && by != null && to != _free) {
      _flashes.add(_Flash(_outline((i) => won[i] == 1), by.color));
      _redraw({by.id});
    }
    if (p == _me) {
      _deadAt = time;
      _lives--;
      fx.shake(16);
      sfx(Sfx.boom);
      buzz(2);
      if (by != null) _notes[1] = _Note('${by.name} got you', shade(by.color, -.2), 22);
      if (_lives == 0) {
        final cut = _cuts == 0 ? '' : ' and you caught $_cuts';
        after(.8, () => lose('You owned ${_percent(_bestShare)} of the world$cut'));
      }
    } else if (by == _me) {
      _cuts++;
      _score += 50;
      _notes[1] = _Note('${p.name} is out!', shade(p.color, -.2), 22);
      _gain(n, cut: true);
      sfx(Sfx.goal);
      buzz(1);
    }
    refresh();
  }

  // ---- Moving ----

  @override
  void onDown(Offset p) => _from = p;
  @override
  void onMove(Offset p) {
    if (_from == null) return;
    final d = p - _from!;
    if (d.distance < 7) return;
    _me.want = d.direction;
    _auto = 0;
    if (d.distance > 42) _from = p - d / d.distance * 42;
  }

  @override
  void onUp(Offset p) => _from = null;

  double _turn(double a, double b, double m) {
    var d = (b - a) % (2 * pi);
    if (d > pi) d -= 2 * pi;
    return a + d.clamp(-m, m);
  }

  void _move(_Player p, double dt, double speed, double turn) {
    p.safe = max(0, p.safe - dt);
    p.fast = max(0, p.fast - dt);
    p.dir = _turn(p.dir, p.want, dt * turn);
    final was = p.head;
    // At the shore you slide along, you never fall off.
    p.head = _clampIn(was + Offset.fromDirection(p.dir, speed * (p.fast > 0 ? 1.55 : 1) * dt), 12);
    final home = _owner(p.head) == p.id;
    if (home) {
      if (p.out) _close(p);
    } else if (!p.out) {
      p.trail.add(was);
      p.reach = Rect.fromCircle(center: was, radius: 1);
    } else if ((p.head - p.trail.last).distance >= _step) {
      p.trail.add(p.head);
      p.reach = p.reach.expandToInclude(Rect.fromCircle(center: p.head, radius: 1));
    }
    for (var i = _bolts.length - 1; i >= 0; i--) {
      if ((_bolts[i] - p.head).distance > 26) continue;
      if (p == _me) {
        fx.burst(_view(_bolts[i]), Pal.sun, stars: true);
        _notes[0] = _Note('Faster!', const Color(0xFFE08A00), 17);
        sfx(Sfx.whoosh);
      }
      _bolts.removeAt(i);
      p.fast = 4;
    }
  }

  /// Is the line of [p] touched at [q]?
  bool _touches(_Player p, Offset q, double r) {
    if (!p.out || !p.reach.inflate(r).contains(q)) return false;
    for (final t in p.trail) if ((t - q).distanceSquared < r * r) return true;
    return (p.head - q).distanceSquared < r * r * .5;
  }

  // ---- The animals played by the phone ----

  Offset _wayHome(_Player p) {
    final c = _at(p.head), x0 = c % _n, y0 = c ~/ _n;
    for (var r = 1; r < 46; r++) {
      var best = -1, bd = 1e9;
      for (var k = -r; k <= r; k++) {
        for (final (x, y) in [(x0 + k, y0 - r), (x0 + k, y0 + r), (x0 - r, y0 + k), (x0 + r, y0 + k)]) {
          if (x < 0 || y < 0 || x >= _n || y >= _n || _own[y * _n + x] != p.id) continue;
          final d = (_centre(y * _n + x) - p.head).distanceSquared;
          if (d < bd) {
            bd = d;
            best = y * _n + x;
          }
        }
      }
      if (best >= 0) return _centre(best);
    }
    return p.anchor;
  }

  /// A loop outside the own land: out, along, and home again.
  void _makePlan(_Player p) {
    p.plan.clear();
    final long = (70 + 130 * _heat) * (.7 + rng.nextDouble() * .7);
    for (var k = 0; k < 10; k++) {
      final a = rng.nextDouble() * 2 * pi, o = Offset.fromDirection(a, cell);
      var e = p.head;
      var steps = 0;
      while (_owner(e) == p.id && steps++ < 160) e += o;
      if (!_inside(e, 40)) continue;
      final side = Offset.fromDirection(a + (rng.nextBool() ? 1 : -1) * pi / 2, long * (.7 + rng.nextDouble() * .6));
      final far = e + Offset.fromDirection(a, long);
      if (!_inside(far, 30) && k < 7) continue;
      p.plan.addAll([e, _clampIn(far, 24), _clampIn(far + side, 24), _clampIn(e + side * .9, 24)]);
      return;
    }
    p.plan.add(p.anchor);
  }

  void _think(_Player p, double dt) {
    p.think -= dt;
    if (p.plan.isNotEmpty && (p.plan.first - p.head).distance < 18) p.plan.removeAt(0);
    if (p.think <= 0) {
      p.think = .16 + rng.nextDouble() * .14;
      final others = [if (_deadAt < 0) _me, ..._bots]..remove(p);
      if (p.out) {
        // Someone comes close to the line: home, quickly.
        final care = 50 + 110 * _heat;
        if (rng.nextDouble() < .5 + _heat * .5 && others.any((o) => _touches(p, o.head, care))) {
          p.plan
            ..clear()
            ..add(_wayHome(p));
          p.think = .3;
          p.want = (p.plan.first - p.head).direction;
          return;
        }
      }
      // A line of someone else within reach is a chance.
      final sight = 70 + 170 * _heat;
      if (p.trail.length < 40 && rng.nextDouble() < .12 + _heat * .5) {
        Offset? prey;
        var near = sight;
        for (final o in others) {
          if (!o.out || o.safe > 0 || !o.reach.inflate(sight).contains(p.head)) continue;
          for (var i = 0; i < o.trail.length; i += 3) {
            final d = (o.trail[i] - p.head).distance;
            if (d < near) {
              near = d;
              prey = o.trail[i];
            }
          }
        }
        if (prey != null) {
          p.plan
            ..clear()
            ..add(prey);
        }
      }
      if (p.plan.isEmpty) p.out ? p.plan.add(_wayHome(p)) : _makePlan(p);
    }
    if (p.plan.isNotEmpty) p.want = (p.plan.first - p.head).direction;
  }

  // ---- One step of the game ----

  @override
  void update(double dt) {
    for (final f in _flashes) f.age += dt;
    for (var i = 0; i < 3; i++) {
      final n = _notes[i];
      if (n != null && (n.age += dt) > (i == 0 ? 1.0 : 1.8)) _notes[i] = null;
    }
    _flashes.removeWhere((f) => f.age > .7);
    if (time < .8) return;
    const speed = 138.0;
    _auto = max(0, _auto - dt);
    if (_deadAt < 0 && !over) {
      if (_auto > 0) _think(_me, dt);
      _move(_me, dt, speed * 1.05, 8.5);
    } else if (_deadAt >= 0 && time - _deadAt > 1.5 && _lives > 0) {
      _me = _Player(1, _mine, 1, 'You', _openPlace(64, force: true) ?? Offset.zero, -pi / 2)..safe = 2.5;
      _settle(_me, 64);
      _deadAt = -1;
      _cam = _me.head;
      _notes[1] = _Note('Go!', shade(_mine, -.25), 26);
      refresh();
    }
    for (final b in [..._bots]) {
      if (b.dead) continue;
      _think(b, dt);
      _move(b, dt, speed * (.8 + .2 * _heat), 6.5);
    }
    // Who crosses whose line?
    final all = [if (_deadAt < 0) _me, ..._bots];
    for (final a in all) {
      for (final b in all) {
        if (a == b || a.dead || b.dead || b.safe > 0 || over) continue;
        if (_touches(b, a.head, 13)) _die(b, a);
      }
    }
    _bots.removeWhere((b) => b.dead);
    // Newcomers, one at a time.
    _next -= dt;
    if (_next <= 0) {
      _next = 2.5;
      if (_bots.length < _crowd) _newBot();
      if (_bolts.length < 5) _bolt();
    }
    _rankIn -= dt;
    if (_rankIn <= 0) {
      _rankIn = .5;
      _order();
    }
    if (_deadAt < 0) _cam = approachO(_cam, _me.head, dt, 8);
    // The view steps back a little as the land grows.
    final big = max(1, min(1.5, size.shortestSide / 430)), goal = big * (1 - .3 * clamp01(sqrt(_share(_me)) * 1.6));
    _zoom = approach(_zoom, goal, dt, 2);
  }

  void _order() {
    _rank = [if (_deadAt < 0) _me, ..._bots]..sort((a, b) => b.cells - a.cells);
    for (final p in _rank) p.shown = p.cells;
    final first = _rank.isNotEmpty && _rank.first == _me;
    if (first && !_wasFirst && time > 1) {
      _notes[2] = _Note('You are number 1!', const Color(0xFFE08A00), 22);
      sfx(Sfx.combo);
      buzz(1);
    }
    _wasFirst = first;
    refresh();
  }

  @override
  List<Chip2> chips() => [
        Chip2('Score', '$_score', color: Pal.sun),
        Chip2('Caught', '$_cuts'),
      ];

  @override
  bool hint() {
    _auto = 3;
    return true;
  }

  // ---- Drawing ----

  Offset _view(Offset p) => mid + (p - _cam) * _zoom;

  @override
  void paintWorld(Canvas c, Rect screen) {
    final z = _zoom * (.5 + .5 * easeOut(time / .9));
    c.save();
    c.clipRect(screen);
    c.drawRect(screen, fill(const Color(0xFF8FD9C4)));
    c.translate(mid.dx, mid.dy);
    c.scale(z);
    c.translate(-_cam.dx, -_cam.dy);
    final seen = Rect.fromLTRB((screen.left - mid.dx) / z, (screen.top - mid.dy) / z, (screen.right - mid.dx) / z, (screen.bottom - mid.dy) / z).shift(_cam);
    // The ground with its shore.
    c.drawPath(_shore.shift(const Offset(0, 14)), fill(const Color(0xFF5FB39C)));
    c.drawPath(_shore, fill(const Color(0xFFF1FBF6)));
    final dot = fill(const Color(0xFFDDF2E9));
    const st = 46.0;
    for (var y = (seen.top / st).floor(); y <= seen.bottom / st + 1; y++) {
      for (var x = (seen.left / st).floor() - 1; x <= seen.right / st + 1; x++) {
        final p = Offset((x + (y.isOdd ? .5 : 0)) * st, y * st);
        if (_inside(p, 12)) c.drawCircle(p, 3.2, dot);
      }
    }
    final all = [..._bots, if (_deadAt < 0) _me], near = seen.inflate(24);
    final lands = [for (final p in all) if (p.land != null && p.bounds.overlaps(near)) p];
    for (final p in lands) c.drawPath(p.land!.shift(const Offset(0, 11)), fill(const Color(0x2214705A)));
    for (final p in lands) c.drawPath(p.land!.shift(const Offset(0, 6)), fill(shade(p.color, -.3)));
    for (final p in lands) c.drawPath(p.land!, fill(p.color));
    for (final f in _flashes) {
      final k = f.age / .7;
      c.drawPath(f.path, fill(alpha(Color.lerp(Colors.white, f.color, k * .6)!, (1 - k) * .85)));
    }
    for (final b in _bolts) {
      if (near.contains(b)) _drawBolt(c, b + Offset(0, sin(time * 3 + b.dx) * 3), 15);
    }
    for (final p in all) {
      if (!p.out || !p.reach.inflate(20).overlaps(near)) continue;
      final path = Path()..moveTo(p.trail.first.dx, p.trail.first.dy);
      for (final t in p.trail.skip(1)) path.lineTo(t.dx, t.dy);
      path.lineTo(p.head.dx, p.head.dy);
      c.drawPath(path, stroke(shade(p.color, -.12), _width)..strokeJoin = StrokeJoin.round);
      c.drawPath(path, stroke(Color.lerp(p.color, Colors.white, .52)!, _width - 4.5)..strokeJoin = StrokeJoin.round);
    }
    for (final p in all) if (near.contains(p.head)) _drawHead(c, p);
    c.restore();
  }

  void _drawHead(Canvas c, _Player p) {
    final blink = p.safe > 0 && p == _me && time > 2 && (time * 7).floor().isEven;
    final h = p.head, r = 15.0 * (p == _me ? 1.1 : 1);
    if (p.fast > 0) {
      for (var i = 1; i < 4; i++) c.drawCircle(h - Offset.fromDirection(p.dir, i * 9.0), r * (1 - i * .2), fill(alpha(Pal.sun, .5 - i * .12)));
    }
    c.drawCircle(h + const Offset(0, 4), r * 1.18, fill(const Color(0x33000000)));
    c.drawCircle(h, r * 1.22, fill(Colors.white));
    c.drawCircle(h, r * 1.06, fill(blink ? Colors.white : p.color));
    zooHead(c, h, r * .74, p.kind, pose: ZooPose(look: Offset.fromDirection(p.dir), joy: p == _me && p.fast > 0 ? 1 : 0));
    if (_rank.isNotEmpty && _rank.first == p) _crown(c, h - Offset(0, r * 1.55 + sin(time * 4)), r * .62);
    if (p != _me) text(c, p.name, h - Offset(0, r * (_rank.isNotEmpty && _rank.first == p ? 2.55 : 1.8)), 11.5, shade(p.color, -.5));
  }

  void _drawBolt(Canvas c, Offset p, double r) {
    c.drawCircle(p, r * 1.35, fill(alpha(Pal.sun, .28)));
    c.drawCircle(p, r, fill(Colors.white));
    c.drawCircle(p, r * .84, fill(Pal.sun));
    c.drawPath(polygon([for (final (x, y) in const [(.12, -.62), (-.42, .12), (-.04, .12), (-.14, .62), (.42, -.12), (.04, -.12)]) p + Offset(x, y) * r]), fill(Colors.white));
  }

  @override
  void paint(Canvas c) {
    final show = easeOut((time - .5) / .4);
    if (show <= 0) return;
    _table(c, show);
    _map(c, show);
    for (var i = 0; i < 3; i++) {
      final n = _notes[i];
      if (n == null) continue;
      final end = i == 0 ? 1.0 : 1.8, a = clamp01((end - n.age) / .25);
      final p = i == 0 ? _view(_me.head) - Offset(0, 52 + 18 * easeOut(n.age)) : Offset(size.width / 2, size.height * .5 - (i == 1 ? 118 : 164));
      final w = textWidth(n.s, n.size) + n.size * 1.3, h = n.size * 1.65;
      at(c, p, backOut(n.age / .22), () {
        rr(c, Rect.fromCenter(center: const Offset(0, 2.5), width: w, height: h), h / 2, alpha(Colors.black, .18 * a));
        rr(c, Rect.fromCenter(center: Offset.zero, width: w, height: h), h / 2, alpha(n.color, a));
        text(c, n.s, Offset.zero, n.size, alpha(Colors.white, a));
      });
    }
  }

  /// The best four, and always you.
  void _table(Canvas c, double show) {
    if (_rank.isEmpty) return;
    final mine = _rank.indexOf(_me);
    final rows = [for (var i = 0; i < min(5, _rank.length); i++) i];
    if (mine >= 5) rows[4] = mine;
    const w = 142.0, h = 22.0;
    final left = size.width - w - 8 + (1 - show) * 170;
    for (final (k, i) in rows.indexed) {
      final p = _rank[i], r = Rect.fromLTWH(left, 6 + k * (h + 3), w, h);
      rr(c, r.inflate(1.5), 7, alpha(Colors.white, p == _me ? 1 : .55));
      rr(c, r, 6, p.color);
      final b = Rect.fromLTWH(r.left + 2, r.top + 2, 20, h - 4);
      rr(c, b, 5, const Color(0x40000000));
      i == 0 ? _crown(c, b.center + const Offset(0, .5), 7) : text(c, '${i + 1}', b.center, 11.5, Colors.white);
      textLeft(c, p == _me ? 'YOU' : p.name, Offset(r.left + 27, r.center.dy), 11.5, Colors.white, maxWidth: 68);
      final v = Rect.fromLTWH(r.right - 47, r.top + 2, 45, h - 4);
      rr(c, v, 5, const Color(0x33000000));
      text(c, '${(p.shown / _total * 100).toStringAsFixed(1)}%', v.center, 11, Colors.white);
    }
  }

  /// The whole world, small.
  void _map(Canvas c, double show) {
    final r = min(46.0, size.width * .12), p = Offset(r + 16, size.height - r - 16), k = r / _radius;
    c.save();
    c.translate(p.dx - (1 - show) * 130, p.dy);
    c.scale(k);
    c.drawPath(_shore, stroke(const Color(0xCC2B4A48), 9 / k)..strokeJoin = StrokeJoin.round);
    c.drawPath(_shore, fill(Colors.white));
    for (final b in _rank) if (b.land != null && !b.dead) c.drawPath(b.small, fill(b.color));
    for (final b in _bots) c.drawCircle(b.head, 1.6 / k, fill(Pal.ink));
    if (_deadAt < 0) {
      c.drawCircle(_me.head, 4.6 / k, fill(Colors.white));
      c.drawCircle(_me.head, 3.2 / k, fill(_mine));
    }
    c.restore();
  }
}

/// A crown centred on [p]; [w] is half its width.
void _crown(Canvas c, Offset p, double w) {
  final path = polygon([
    for (final (x, y) in const [(-.82, .6), (-1.0, -.42), (-.46, .02), (0.0, -.72), (.46, .02), (1.0, -.42), (.82, .6)]) p + Offset(x, y) * w,
  ]);
  c.drawPath(path, stroke(const Color(0xFF5A3208), w * .32)..strokeJoin = StrokeJoin.round);
  c.drawPath(path, fill(const Color(0xFFFFC72E)));
  c.drawCircle(p + Offset(0, w * .28), w * .16, fill(const Color(0xFFF0355A)));
}

void _thumb(Canvas c, Size s) {
  // On a wide picture the lands at the sides run on to the edges.
  final h = s.height, w = min(s.width, h * 1.12);
  c.translate((s.width - w) / 2, 0);
  Offset o(double x, double y) => Offset(x * w, y * h);

  /// A land with round corners and a darker lower side.
  void land(List<Offset> p, Color col) {
    final path = Path(), n = p.length, a = (p[n - 1] + p[0]) / 2;
    path.moveTo(a.dx, a.dy);
    for (var i = 0; i < n; i++) {
      final e = (p[i] + p[(i + 1) % n]) / 2;
      path.quadraticBezierTo(p[i].dx, p[i].dy, e.dx, e.dy);
    }
    path.close();
    c.drawPath(path.shift(Offset(0, w * .075)), fill(const Color(0x2414705A)));
    c.drawPath(path.shift(Offset(0, w * .04)), fill(shade(col, -.3)));
    c.drawPath(path, fill(col));
  }

  final end = artSplit ? o(.9, .8) : o(.72, .74);
  final way = Path()
    ..moveTo(w * .3, h * .5)
    ..cubicTo(w * .55, h * .1, w * .98, h * .22, end.dx, end.dy);
  if (artBack) {
    land([o(.5, -.02), o(.62, .3), o(.95, .34), o(1.25, .3), o(2.4, .46), o(2.4, -.1), o(1.2, -.02), o(.9, .06)], const Color(0xFFFF7A1A));
    land([o(.42, 1.25), o(.5, .92), o(.78, 1.0), o(1.0, 1.1), o(1.05, 1.4), o(.5, 1.5)], const Color(0xFF22A7F2));
    land([o(-1.6, .36), o(-.2, .24), o(.1, .2), o(.42, .32), o(.5, .62), o(.3, .8), o(.24, 1.05), o(-.1, 1.2), o(-1.6, 1.2)], _mine);
    c.drawPath(way, stroke(shade(_mine, -.12), w * .115));
    c.drawPath(way, stroke(Color.lerp(_mine, Colors.white, .52)!, w * .08));
  }
  if (!artFront) return;
  final r = w * .135;
  c.drawCircle(end + Offset(0, r * .22), r * 1.2, fill(const Color(0x33000000)));
  c.drawCircle(end, r * 1.2, fill(Colors.white));
  c.drawCircle(end, r * 1.05, fill(_mine));
  zooHead(c, end, r * .74, 1, pose: const ZooPose(joy: 1));
  _crown(c, end - Offset(0, r * 1.45), r * .62);
}
