import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import 'discs.dart';
import 'versus.dart';

const poolDef = GameDef(
  id: 'pool',
  title: 'Pool',
  color: Color(0xFF1B8A5A),
  card: Color(0xFFF79A79),
  ink: Color(0xFF5B2B1E),
  goal: 'Clear your balls, then sink the black one',
  howTo: [
    'Pull back anywhere on the table to aim, like a slingshot. Let go to shoot.',
    'You play red. Pot a red ball and you go again.',
    'Sink the black ball last. Potting it too early loses, and potting the white ball ends your turn.',
  ],
  create: PoolGame.new,
  thumb: _thumb,
  wide: true,
  twoPlayers: true,
);

const _h = 1.82, _r = .034, _pr = .062;
const _pockets = [Offset(-.008, -.008), Offset(1.008, -.008), Offset(-.022, _h / 2), Offset(1.022, _h / 2), Offset(-.008, _h + .008), Offset(1.008, _h + .008)];

// Table measures, in widths of the cloth between the cushions.
const _cush = .047, _line = .015, _wood = .066, _rim = .017, _edge = _cush + _line + _wood + _rim;
const _holes = [
  (Offset(-.024, -.024), .066), (Offset(1.024, -.024), .066), (Offset(-.046, _h / 2), .056), (Offset(1.046, _h / 2), .056), //
  (Offset(-.024, _h + .024), .066), (Offset(1.024, _h + .024), .066),
];
const _cloth = Color(0xFF00763B), _clothDark = Color(0xFF016934), _cushion = Color(0xFF0AA546), _cushionLit = Color(0xFF00C445);
const _brown = Color(0xFF93533E), _brownDark = Color(0xFF67392B);

class PoolGame extends MiniGame with Versus {
  late DiscWorld w;
  late Disc cue;
  late Rect tb;
  late double u;
  Offset? _from;
  Offset _pull = Offset.zero;
  bool _rolling = false, _foul = false, _again = false;
  int _loser = 0;
  final _drops = <(Offset, int, double)>[];
  Offset? _botDir;
  double _botAt = 0, _botPower = 0;

  /// How far the table has stepped back: 0 fills the board, 1 is a full pull.
  double _far = 0;
  double get _scale => 1 - .28 * _far;

  /// Strength of the shot being aimed right now, 0 to 1.
  double get _power => cue.out
      ? 0
      : _botDir != null
          ? _botPower * easeOut((time - _botAt) / .6)
          : (_from == null ? 0 : clamp01(_pull.distance / (u * .55)));

  @override
  Color get bg => turn == 1 ? const Color(0xFFF79A79) : const Color(0xFF64ADD2);
  @override
  int scoreOf(int side) => _total - _left(side);
  late int _total;
  int _left(int side) => w.discs.where((d) => !d.out && d.kind == side).length;

  @override
  void start() {
    _total = twoPlayers ? 7 : spec.lerpInt(3, 7);
    final kinds = [for (var i = 0; i < _total; i++) ...[1, 2]]..shuffle(rng);
    final spots = <Offset>[];
    for (var row = 0; spots.length < kinds.length + 1; row++) {
      for (var i = 0; i <= row; i++) spots.add(Offset(.5 + (i - row / 2) * _r * 2.06, _h * .3 - row * _r * 1.8));
    }
    kinds.insert(min(4, kinds.length), 3); // Black sits in the middle.
    final d = [for (final (i, k) in kinds.indexed) Disc(spots[i], _r, k)];
    final rnd = Random(3);
    for (final x in d) {
      final a = rnd.nextDouble() * 6, z = rnd.nextDouble() * 2 - 1, q = sqrt(1 - z * z);
      x
        ..sx = cos(a) * q
        ..sy = sin(a) * q
        ..sz = z;
    }
    cue = Disc(const Offset(.5, _h * .76), _r, 0);
    w = DiscWorld([cue, ...d], friction: .34, bounce: .95, walls: (d) => _wall(d, true), onHit: (a, b, s) {
      if (s > .05) sfx(Sfx.hit, volume: min(1, s * .5));
    });
  }

  double _wall(Disc d, bool loud) {
    for (final q in _pockets) {
      final l = (d.p - q).distance;
      if (l < _pr * .92) {
        d.out = true;
        d.v = Offset.zero;
        if (loud) _potted(d, q);
        return 0;
      }
      if (l < _pr * 1.28) return 0;
    }
    var hit = 0.0;
    var x = d.p.dx, y = d.p.dy, vx = d.v.dx, vy = d.v.dy;
    if (x < _r || x > 1 - _r) {
      x = x.clamp(_r, 1 - _r);
      hit = vx.abs();
      vx = (x < .5 ? 1 : -1) * vx.abs() * .8;
    }
    if (y < _r || y > _h - _r) {
      y = y.clamp(_r, _h - _r);
      hit = max(hit, vy.abs());
      vy = (y < .5 ? 1 : -1) * vy.abs() * .8;
    }
    if (hit > 0) {
      d.p = Offset(x, y);
      d.v = Offset(vx, vy);
      if (loud && hit > .15) sfx(Sfx.bounce, volume: min(.6, hit * .3));
    }
    return hit;
  }

  void _potted(Disc d, Offset q) {
    _drops.add((q, d.kind, time));
    sfx(Sfx.pocket);
    buzz(1);
    final p = _onScreen(q);
    if (d.kind == 0) {
      _foul = true;
      fx.say('White ball!', Offset(p.dx.clamp(80, size.width - 80).toDouble(), max(50, p.dy)), Colors.white, size: 22);
    } else if (d.kind == 3) {
      final done = _left(turn) == 0 && !_foul;
      _loser = done ? 3 - turn : turn;
    } else {
      if (d.kind == turn) _again = true;
      fx.burst(p, d.kind == 1 ? p1Color : p2Color, stars: true);
    }
    refresh();
  }

  @override
  void layout() {
    // As large as the board allows; on a tall phone the wood may touch the sides.
    u = min((size.width + 6) / (1 + _edge * 2), (size.height - 10) / (_h + _edge * 2));
    tb = Rect.fromCenter(center: size.center(Offset.zero), width: u, height: u * _h);
  }

  /// Table point to screen point with the current zoom, for effects.
  Offset _onScreen(Offset p) => mid + (_px(p) - mid) * _scale;

  Offset _px(Offset p) => tb.topLeft + p * u;

  @override
  List<Chip2> chips() => versusChips([Chip2('To pot', '${_left(turn) == 0 ? 'Black' : _left(turn)}')]);

  @override
  bool get canTouch => super.canTouch && !_rolling;

  @override
  void onDown(Offset p) {
    if (!canTouch) return;
    _from = p;
    _pull = Offset.zero;
  }

  @override
  void onMove(Offset p) {
    if (_from == null) return;
    var d = p - _from!;
    final m = u * .55;
    if (d.distance > m) d = d / d.distance * m;
    _pull = d;
    wake(.6);
  }

  @override
  void onUp(Offset p) {
    if (_from == null) return;
    _from = null;
    final k = _pull.distance / (u * .55);
    if (k > .08) _shoot(-_pull / _pull.distance, k);
    _pull = Offset.zero;
  }

  void _shoot(Offset dir, double power) {
    cue.v = dir * (.35 + 2.75 * power);
    _rolling = true;
    _foul = _again = false;
    sfx(Sfx.hit);
    sfx(Sfx.kick, volume: power * .6);
    buzz(1);
    wake(3);
  }

  void _stopped() {
    _rolling = false;
    if (_loser > 0) {
      if (_foul) _loser = turn; // White and black together always loses.
      final me = _loser == 2;
      after(.5, () => finishMatch(me ? 1 : 0, me ? 0 : 1, stars: _left(2) >= _total * .6 ? 3 : (_left(2) > 1 ? 2 : 1), note: me ? 'Black ball down' : (_left(1) > 0 && turn == 1 ? 'The black ball went in too early' : 'The bot sank the black ball')));
      return;
    }
    if (_foul) {
      cue
        ..out = false
        ..v = Offset.zero;
      var y = _h * .76;
      cue.p = Offset(.5, y);
      while (w.discs.any((d) => d != cue && !d.out && (d.p - cue.p).distance < _r * 2.1)) {
        y += .02;
        cue.p = Offset(.5 + sin(y * 40) * .15, y > _h - .1 ? y = _h * .6 : y);
      }
    }
    passTo(_again && !_foul ? turn : 3 - turn, wait: .5);
  }

  /// Finds a shot for the side to move: pocket, ghost ball and a clear path.
  (Offset, double) _think(double skill) {
    final kind = _left(turn) == 0 ? 3 : turn;
    final own = w.discs.where((d) => !d.out && d.kind == kind).toList();
    bool clear(Offset a, Offset b, List<Disc> skip) {
      final d = b - a, l = d.distance;
      for (final o in w.discs) {
        if (o.out || skip.contains(o)) continue;
        final t = ((o.p - a).dx * d.dx + (o.p - a).dy * d.dy) / (l * l);
        if (t < 0 || t > 1) continue;
        if ((a + d * t - o.p).distance < _r * 1.96) return false;
      }
      return true;
    }

    Offset? dir;
    var best = -1e9, pw = .5;
    for (final o in own) {
      for (final (i, q0) in _pockets.indexed) {
        final q = Offset.lerp(q0, const Offset(.5, _h / 2), .03)!;
        final to = q - o.p, ghost = o.p - to / to.distance * (_r * 2);
        if (ghost.dx < _r * .8 || ghost.dx > 1 - _r * .8 || ghost.dy < _r * .8 || ghost.dy > _h - _r * .8) continue;
        final aim = ghost - cue.p;
        if (aim.distance < .01) continue;
        final cut = (aim.dx * to.dx + aim.dy * to.dy) / (aim.distance * to.distance);
        if (cut < .25 || !clear(cue.p, ghost, [cue, o]) || !clear(o.p, q, [cue, o])) continue;
        // Side pockets only take balls that come in straight.
        if ((i == 2 || i == 3) && to.dy.abs() > to.dx.abs() * 1.1) continue;
        final s = cut * 2 - to.distance - aim.distance * .4;
        if (s > best) {
          best = s;
          dir = aim / aim.distance;
          pw = ((aim.distance * .28 + to.distance * .42) / cut + .1).clamp(.2, .95);
        }
      }
    }
    if (dir == null) {
      own.sort((a, b) => (a.p - cue.p).distance.compareTo((b.p - cue.p).distance));
      final t = own.where((o) => clear(cue.p, o.p, [cue, o])).firstOrNull ?? own.first, d = t.p - cue.p;
      dir = d / d.distance;
      pw = .55;
    }
    final e = (rng.nextDouble() + rng.nextDouble() - 1) * (1 - skill) * .13;
    return (Offset.fromDirection(dir.direction + e), pw);
  }

  @override
  void botMove() {
    busy = true;
    final (d, p) = _think(.12 + spec.t * .85);
    _botDir = d;
    _botPower = p;
    _botAt = time;
    after(.85, () {
      _botDir = null;
      busy = false;
      _shoot(d, p);
    });
  }

  @override
  bool hint() {
    if (!canTouch) return false;
    final (d, p) = _think(1);
    _shoot(d, p);
    return true;
  }

  @override
  List<Tool> tools() => [hintTool(label: 'Best shot')];

  @override
  void update(double dt) {
    // The zoom follows the pull: the further back, the smaller the table.
    final to = _power;
    if (_far != to) {
      _far = approach(_far, to, dt, to > 0 ? 20 : 7);
      if ((_far - to).abs() < .003) _far = to;
      wake(.3);
    }
    if (!_rolling) return;
    w.advance(dt);
    wake(.6);
    if (w.still && !over) _stopped();
  }

  @override
  void paint(Canvas c) {
    c.save();
    c.translate(mid.dx, mid.dy);
    c.scale(_scale);
    c.translate(-mid.dx, -mid.dy);
    _scene(c);
    c.restore();
  }

  void _scene(Canvas c) {
    final k = appear(0, dur: .5);
    if (k <= 0) return;
    at(c, tb.center, k, () {
      c.translate(-tb.center.dx, -tb.center.dy);
      _table(c);
    });
    for (final (q, kind, t) in _drops) {
      final a = (time - t) / .3;
      if (a < 1) _ballAt(c, _px(q), _r * u * (1 - a), kind, null);
    }
    _drops.removeWhere((d) => time - d.$3 > .4);

    final aiming = _pull.distance > u * .045;
    final dir = _botDir ?? (aiming ? -_pull / _pull.distance : null);
    if (!cue.out && time > 1.2) {
      if (dir != null) {
        _streak(c, _px(cue.p), dir, _power);
        _guide(c, dir);
      } else if (canTouch) {
        c.drawCircle(_px(cue.p), _r * u * 2.2, fill(const Color(0xFF6CB143)));
      }
    }
    for (final (i, d) in w.discs.indexed) {
      if (d.out) continue;
      final e = appear(i + 6, step: .035);
      if (e > 0) _ballAt(c, _px(d.p), _r * u * e, d.kind, d);
    }
  }

  void _table(Canvas c) {
    Rect grown(double k) => tb.inflate(k * u);
    rr(c, grown(_edge), .11 * u, Colors.black);
    rr(c, grown(_edge - _rim), .094 * u, _brown);
    for (final (q, r) in _holes) c.drawCircle(_px(q), (r + .013) * u, fill(_brownDark));
    c.drawRect(grown(_cush + _line), fill(_brownDark));

    // Cloth: a darker band along the cushions and around the pockets.
    c.save();
    c.clipRect(grown(_cush));
    c.drawRect(grown(_cush), fill(_clothDark));
    rr(c, grown(-.04), .055 * u, _cloth);
    for (final (q, r) in _holes) c.drawCircle(_px(q), (r + .013) * u, fill(_clothDark));
    c.restore();

    // Cushions: [a] to [b] along the rail; the ends are cut towards the pockets.
    void cushion(double a, double b, double cutA, double cutB, Offset Function(double along, double out) at) {
      Path shape(double lip) {
        final p0 = _px(at(a, _cush)), p1 = _px(at(a + cutA, lip)), p2 = _px(at(b - cutB, lip)), p3 = _px(at(b, _cush));
        final soft = .014 * u;
        Offset near(Offset from, Offset to) => from + (to - from) / (to - from).distance * soft;
        final a1 = near(p1, p0), b1 = near(p1, p2), a2 = near(p2, p1), b2 = near(p2, p3);
        return Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(a1.dx, a1.dy)
          ..quadraticBezierTo(p1.dx, p1.dy, b1.dx, b1.dy)
          ..lineTo(a2.dx, a2.dy)
          ..quadraticBezierTo(p2.dx, p2.dy, b2.dx, b2.dy)
          ..lineTo(p3.dx, p3.dy)
          ..close();
      }

      c.drawPath(shape(0), fill(_cushionLit));
      c.save();
      c.clipPath(shape(0));
      c.drawPath(shape(.012), fill(_cushion));
      c.restore();
    }

    for (final up in [true, false]) {
      cushion(.036, .964, .044, .044, (x, o) => Offset(x, up ? -o : _h + o));
    }
    for (final left in [true, false]) {
      Offset at(double y, double o) => Offset(left ? -o : 1 + o, y);
      cushion(.036, _h / 2 - .052, .044, .014, at);
      cushion(_h / 2 + .052, _h - .036, .014, .044, at);
    }
    for (final (q, r) in _holes) c.drawCircle(_px(q), r * u, fill(Colors.black));
  }

  /// The picture on the menu card.
  void still(Canvas c, Size s) {
    final k = min(s.width, s.height * 1.15);
    u = k * 1.62;
    tb = Rect.fromLTWH(0, 0, u, u * _h);
    c.translate(s.width / 2 - k * .2, k * .235);
    c.rotate(.1);
    c.translate(-_px(_holes[0].$1).dx, -_px(_holes[0].$1).dy);
    _table(c);

    const red = Offset(.115, .125), to = Offset(-.024, -.024), white = Offset(.27, .275);
    final out = (to - red) / (to - red).distance, touch = red - out * (_r * 2), aim = (touch - white) / (touch - white).distance;
    _streak(c, _px(white), aim, .3);
    _tube(c, _px(white), _px(touch), Colors.white, .5, .3);
    c.drawCircle(_px(touch), _r * u * .95, fill(alpha(Colors.white, .26)));
    c.drawCircle(_px(touch), _r * u * .95, stroke(alpha(Colors.white, .62), max(1.4, u * .006)));
    _tube(c, _px(red), _px(red + out * .15), const Color(0xFFC3DC2B), .85, .05);
    for (final (q, kind, x, y, z) in const [
      (red, 1, .5, .55, .67), (white, 0, .1, -.1, .98), (Offset(.36, .085), 2, -.5, .5, .7), //
      (Offset(.09, .285), 3, .0, .0, 1.0), (Offset(.47, .2), 1, -.6, -.4, .69),
    ]) {
      _ballAt(c, _px(q), _r * u, kind, Disc(q, _r, kind)..sx = x..sy = y..sz = z);
    }
  }

  /// The pull, as a beam that starts as wide as the ball and runs to a point.
  void _streak(Canvas c, Offset p, Offset dir, double pull) {
    if (pull <= .02) return;
    final n = Offset(-dir.dy, dir.dx) * (_r * u * .98), end = p - dir * (u * (.1 + .74 * pull));
    c.drawPath(
        polygon([p + n, p - n, end]),
        Paint()
          ..shader = LinearGradient(colors: [alpha(Colors.white, .72), alpha(Colors.white, .42), alpha(Colors.white, .06)], stops: const [0, .45, 1],
                  transform: _Along(p, end))
              .createShader(const Rect.fromLTWH(0, 0, 1, 1)));
  }

  /// A see-through tube as wide as a ball, fading along its way.
  void _tube(Canvas c, Offset a, Offset b, Color col, double from, double to) {
    if ((b - a).distance < 1) return;
    final d = (b - a) / (b - a).distance, n = Offset(-d.dy, d.dx) * (_r * u * .97);
    Paint shade(double k) => Paint()
      ..shader = LinearGradient(colors: [alpha(col, from * k), alpha(col, to * k)], transform: _Along(a, b)).createShader(const Rect.fromLTWH(0, 0, 1, 1));
    c.drawPath(polygon([a + n, b + n, b - n, a - n]), shade(.45));
    for (final s in [1.0, -1.0]) {
      c.drawLine(a + n * s, b + n * s, shade(1)..strokeWidth = max(1.4, u * .006));
    }
  }

  /// Shows where the white ball goes and how the first ball will leave.
  void _guide(Canvas c, Offset dir) {
    var t = 9.0;
    Disc? hit;
    for (final o in w.discs) {
      if (o.out || o == cue) continue;
      final d = o.p - cue.p, along = d.dx * dir.dx + d.dy * dir.dy, off2 = d.distanceSquared - along * along, m = 4 * _r * _r;
      if (along <= 0 || off2 >= m) continue;
      final q = along - sqrt(m - off2);
      if (q < t) {
        t = q;
        hit = o;
      }
    }
    for (final (v, d, lo, hi) in [(cue.p.dx, dir.dx, _r, 1 - _r), (cue.p.dy, dir.dy, _r, _h - _r)]) {
      if (d.abs() < 1e-6) continue;
      final q = ((d > 0 ? hi : lo) - v) / d;
      if (q < t) {
        t = q;
        hit = null;
      }
    }
    final a = _px(cue.p), b = _px(cue.p + dir * t);
    _tube(c, a, b, Colors.white, .5, .3);
    c.drawCircle(b, _r * u * .95, fill(alpha(Colors.white, .26)));
    c.drawCircle(b, _r * u * .95, stroke(alpha(Colors.white, .62), max(1.4, u * .006)));
    if (hit != null) {
      final n = hit.p - (cue.p + dir * t), m = n / n.distance;
      // Longer help line on the gentle levels.
      _tube(c, _px(hit.p), _px(hit.p + m * (.36 - spec.t * .22)), const Color(0xFFC3DC2B), .85, .05);
    }
  }
}

/// Lays a left to right gradient of a unit square along the line from [a] to [b].
class _Along extends GradientTransform {
  const _Along(this.a, this.b);
  final Offset a, b;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final d = b - a;
    return Matrix4(d.dx, d.dy, 0, 0, -d.dy, d.dx, 0, 0, 0, 0, 1, 0, a.dx, a.dy, 0, 1);
  }
}

const _cream = Color(0xFFFFF5E2);

void _ballAt(Canvas c, Offset p, double r, int kind, Disc? d) {
  if (r <= 0) return;
  final col = const [_cream, Color(0xFFF0514E), Color(0xFF0B85D9), Color(0xFF0C0C10)][kind];
  if (!flatArt) {
    c.drawCircle(p + Offset(r * .3, r * .32), r * 1.12, fill(alpha(const Color(0xFF00301A), .2)));
    c.drawCircle(p + Offset(r * .06, r * .08), r * 1.14, fill(alpha(const Color(0xFF00301A), .2)));
  }
  c.drawCircle(p, r, fill(col));
  if (d != null) {
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: p, radius: r)));
    for (final s in [1.0, -1.0]) {
      if (d.sz * s < -.1 || (kind == 0 && s < 0)) continue;
      final q = p + Offset(d.sx * s, d.sy * s) * r * .8;
      final squash = .35 + .65 * clamp01(d.sz * s);
      final wide = kind == 0 ? .24 : 1.0; // The white ball only has a small dot.
      c.save();
      c.translate(q.dx, q.dy);
      c.rotate(atan2(d.sy * s, d.sx * s));
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: r * wide * squash, height: r * wide), fill(kind == 0 ? const Color(0xFFF08A6A) : _cream));
      if (kind == 3 && squash > .7) text(c, '8', Offset.zero, r * .78, Pal.ink);
      c.restore();
    }
    c.restore();
  }
  if (flatArt) return;
  // A soft lit patch, a small highlight and a darker lower edge.
  final all = Rect.fromCircle(center: p, radius: r);
  c.drawCircle(
      p,
      r,
      Paint()
        ..shader = RadialGradient(center: const Alignment(-.25, -.3), radius: .95, colors: [alpha(Colors.black, 0), alpha(Colors.black, kind == 0 ? .1 : .22)], stops: const [.62, 1])
            .createShader(all));
  if (kind == 0) return;
  final patch = Rect.fromCircle(center: p + Offset(-r * .14, -r * .16), radius: r * .7);
  c.drawOval(
      patch,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [alpha(Colors.white, .42), alpha(Colors.white, .04)]).createShader(patch));
  c.drawCircle(p + Offset(-r * .42, -r * .5), r * .14, fill(alpha(Colors.white, .85)));
}

/// A corner of the real table, close up: the red ball is lined up with the pocket.
void _thumb(Canvas c, Size s) {
  flatArt = false; // This picture is the game itself, shading included.
  PoolGame().still(c, s);
}
