import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'draw.dart';

/// The block world behind the menu: islands in the sea, joined by bridges.
/// It is drawn once per screen width and then only moved while scrolling.
class World {
  World._(this.width, this.stops, this.end) {
    for (var i = 0; i < stops.length; i++) {
      if (i + 1 < stops.length) _layer(stops[i] + 40, stops[i + 1], (c) => _bridge(c, stops[i] + 66, stops[i + 1] - 72, i.isEven));
      _layer(stops[i] - 220, stops[i] + 220, (c) {
        c.translate(width / 2, stops[i]);
        c.scale(min(.95, width / 390 * .9));
        _islands[i % _islands.length](_Iso(c));
      });
    }
  }

  static World? _last;

  /// [stops] are the heights at which an island lies open between the cards.
  static World of(double width, List<double> stops, double end) {
    final w = _last;
    if (w != null && w.width == width && w.end == end && w.stops.length == stops.length) return w;
    return _last = World._(width, stops, end);
  }

  final double width, end;
  final List<double> stops;
  final _layers = <(double, double, ui.Picture)>[];

  void _layer(double top, double bottom, void Function(Canvas c) draw) {
    final r = ui.PictureRecorder();
    draw(Canvas(r));
    _layers.add((top, bottom, r.endRecording()));
  }

  void paint(Canvas c, Size s, double scroll) {
    c.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, s.height), const [Color(0xFF1C8DFF), Color(0xFF27CDF8)]));
    c.save();
    c.translate(0, -scroll);
    for (final (a, b, p) in _layers) {
      if (b > scroll - 40 && a < scroll + s.height + 40) c.drawPicture(p);
    }
    c.restore();
  }

  /// Zigzag of planks from [y0] down to [y1].
  void _bridge(Canvas c, double y0, double y1, bool right) {
    const u = 17.0, k = _Iso.k;
    // as many corners as it takes to come back to the middle at [y1]
    final long = (y1 - y0) / k, corners = max(1, (long / (width - 60)).ceil()), reach = long / corners / 2;
    final pts = [Offset(width / 2, y0)];
    for (var i = 0; i < corners; i++) {
      pts.add(Offset(width / 2 + (i.isEven == right ? reach : -reach), y0 + reach * k * (1 + 2 * i)));
    }
    pts.add(Offset(width / 2, y1));
    for (var i = 0; i + 1 < pts.length; i++) {
      final a = pts[i], b = pts[i + 1], alongX = b.dx > a.dx;
      final n = ((b.dx - a.dx).abs() / u);
      c.save();
      c.translate(a.dx, a.dy);
      final g = _Iso(c, u);
      double px(double t) => alongX ? t : -.55;
      double py(double t) => alongX ? -.55 : t;
      // shadow on the water
      g.quad([g.at(px(0) + .3, py(0) + .3, -1.3), g.at(alongX ? n + .3 : .85, alongX ? -.25 : n + .3, -1.3), g.at(alongX ? n + .3 : .85, alongX ? .85 : n + .3, -1.3), g.at(alongX ? .3 : -.25, alongX ? .85 : .3, -1.3)], const Color(0x330B3FA8));
      g.box(px(0), py(0), -.16, alongX ? n : .16, alongX ? .16 : n, .2, _wood);
      for (var t = .15; t < n; t += .62) {
        g.box(px(t), py(t), 0, alongX ? .4 : 1.1, alongX ? 1.1 : .4, .14, _plank);
      }
      g.box(alongX ? 0 : .42, alongX ? .42 : 0, -.12, alongX ? n : .16, alongX ? .16 : n, .2, _wood);
      c.restore();
    }
    // a landing on every corner
    for (var i = 1; i + 1 < pts.length; i++) {
      c.save();
      c.translate(pts[i].dx, pts[i].dy);
      _Iso(c, u)
        ..box(-1, -1, -.55, 2, 2, .5, _wood)
        ..box(-1, -1, -.05, 2, 2, .3, _plank);
      c.restore();
    }
  }
}

typedef _Skin = (Color top, Color left, Color right);
const _Skin _soil = (Color(0xFF5BD267), Color(0xFFD98F55), Color(0xFFFFCB8C));
const _Skin _stone = (Color(0xFFDAD8F0), Color(0xFF8F8CC0), Color(0xFFB9B6DD));
const _Skin _wood = (Color(0xFFB8623F), Color(0xFF7F3B2B), Color(0xFF9B4C34));
const _Skin _plank = (Color(0xFFFFE0AE), Color(0xFFCB7E4C), Color(0xFFE8A468));
const _Skin _leaf = (Color(0xFF43C25A), Color(0xFF14784A), Color(0xFF23984F));
const _Skin _leaf2 = (Color(0xFF6FE07B), Color(0xFF1B8A52), Color(0xFF2DAE5B));
const _Skin _white = (Color(0xFFFFFFFF), Color(0xFFC3C8E6), Color(0xFFE6E9F8));

/// Blocks seen from above at an angle. x runs down to the right, y down to the
/// left, z up.
class _Iso {
  _Iso(this.c, [this.u = 23]);
  final Canvas c;
  final double u;
  static const k = .57;

  Offset at(double x, double y, double z) => Offset((x - y) * u, (x + y) * u * k - z * u * 1.1);

  void quad(List<Offset> p, Color col) {
    final path = Path()..addPolygon(p, true);
    c.drawPath(path, fill(col));
  }

  void box(double x, double y, double z, double w, double d, double h, _Skin s) {
    final t = z + h;
    final a = at(x, y, t), b = at(x + w, y, t), f = at(x + w, y + d, t), l = at(x, y + d, t);
    final b0 = at(x + w, y, z), f0 = at(x + w, y + d, z), l0 = at(x, y + d, z);
    // one silhouette first, so that no water shows between the faces
    quad([a, b, b0, f0, l0, l], s.$3);
    quad([l, f, f0, l0], s.$2);
    quad([f, b, b0, f0], s.$3);
    quad([a, b, f, l], s.$1);
  }

  /// Foam and shadow where a block stands in the water.
  void shore(double x, double y, double w, double d) {
    quad([at(x - .1, y + .1, 0), at(x, y + d, 0), at(x + w * .55, y + d, 0), at(x + w * .3 - .9, y + d + .95, 0), at(x - 1.5, y + d + .6, 0), at(x - 1.5, y + 1, 0)], const Color(0x380A3A9E));
    const e = .24;
    quad([at(x - e, y - e, 0), at(x + w + e, y - e, 0), at(x + w + e, y + d + e, 0), at(x - e, y + d + e, 0)], const Color(0xEEFFFFFF));
  }

  /// Earth with a grass top whose edge hangs down in teeth.
  void grass(double x, double y, double z, double w, double d, double h) {
    box(x, y, z, w, d, h, _soil);
    void teeth(Offset Function(double t, double z) p, double n, Color col) {
      final path = Path()..moveTo(p(0, z + h).dx, p(0, z + h).dy);
      const step = .25;
      var low = true;
      for (var t = 0.0; t < n - .001; t += step) {
        final e = min(t + step, n), v = z + h - (low ? .3 : .15);
        path
          ..lineTo(p(t, v).dx, p(t, v).dy)
          ..lineTo(p(e, v).dx, p(e, v).dy);
        low = !low;
      }
      path
        ..lineTo(p(n, z + h).dx, p(n, z + h).dy)
        ..close();
      c.drawPath(path, fill(col));
    }

    teeth((t, v) => at(x + t, y + d, v), w, const Color(0xFF239A4D));
    teeth((t, v) => at(x + w, y + d - t, v), d, const Color(0xFF38B455));
  }

  void rock(double x, double y, double z, double w, double d, double h) {
    box(x, y, z, w, d, h, _stone);
    final t = z + h, edge = stroke(const Color(0xFFF7F6FF), u * .09, cap: StrokeCap.butt);
    c.drawPath(Path()..addPolygon([at(x, y + d, t), at(x + w, y + d, t), at(x + w, y, t)], false), edge);
    for (final (px, pz) in const [(.18, .3), (.34, .5), (.62, .22)]) {
      final a = x + w * px, b = z + h * pz;
      quad([at(a, y + d, b), at(a + .3, y + d, b), at(a + .3, y + d, b + .3), at(a, y + d, b + .3)], const Color(0xFF7A77AE));
    }
    for (final (py, pz) in const [(.25, .55), (.5, .3)]) {
      final a = y + d * py, b = z + h * pz;
      quad([at(x + w, a, b), at(x + w, a + .3, b), at(x + w, a + .3, b + .3), at(x + w, a, b + .3)], const Color(0xFFA19ECB));
    }
  }

  void shade(double x, double y, double z, double w, double d) =>
      quad([at(x, y, z), at(x + w, y, z), at(x + w, y + d, z), at(x, y + d, z)], const Color(0x26104A2C));

  void tree(double x, double y, double z, [double s = 1]) {
    shade(x - .15 * s, y + .25 * s, z, 1.1 * s, 1.35 * s);
    box(x + .36 * s, y + .36 * s, z, .3 * s, .3 * s, .7 * s, _wood);
    box(x, y, z + .6 * s, s, s, .55 * s, _leaf);
    box(x + .08 * s, y + .08 * s, z + 1.15 * s, .84 * s, .84 * s, .5 * s, _leaf2);
  }

  void flower(double x, double y, double z, Color col) {
    final p = at(x, y, z + .28);
    c.drawLine(at(x, y, z), p, stroke(const Color(0xFF1F9A4A), u * .1));
    for (final o in const [Offset(-1, 0), Offset(1, 0), Offset(0, -.7), Offset(0, .7)]) {
      c.drawOval(Rect.fromCenter(center: p + o * u * .15, width: u * .24, height: u * .18), fill(col));
    }
    c.drawCircle(p, u * .08, fill(const Color(0xFFFFB02E)));
  }

  void tufts(double x, double y, double z) {
    for (final (a, b, s) in const [(0.0, 0.0, .34), (.5, .15, .2), (.2, .55, .24)]) {
      quad([at(x + a, y + b, z), at(x + a + s, y + b, z), at(x + a + s, y + b + s, z), at(x + a, y + b + s, z)], const Color(0xFFA6EE7C));
    }
  }

  /// A white tile lying on the ground with a sign of one of our games.
  void tile(double x, double y, double z, Color col, void Function(Canvas c) sign) {
    shade(x - .1, y + .18, z, 1.35, 1.4);
    box(x, y, z, 1.35, 1.35, .3, _white);
    final o = at(x + .675, y + .675, z + .3);
    c.save();
    // the sign lies flat on the tile
    c.transform((Matrix4.identity()
          ..setEntry(0, 0, u)
          ..setEntry(1, 0, u * k)
          ..setEntry(0, 1, -u)
          ..setEntry(1, 1, u * k)
          ..setEntry(0, 3, o.dx)
          ..setEntry(1, 3, o.dy))
        .storage);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: .54), const Radius.circular(.12)), fill(col));
    sign(c);
    c.restore();
  }
}

// ---- Signs ----

final _w = fill(Colors.white);
void _cross(Canvas c) {
  final p = stroke(Colors.white, .19);
  c.drawLine(const Offset(-.24, -.24), const Offset(.24, .24), p);
  c.drawLine(const Offset(.24, -.24), const Offset(-.24, .24), p);
}

void _ring(Canvas c) => c.drawCircle(Offset.zero, .26, stroke(Colors.white, .17));
void _starSign(Canvas c) => c.drawPath(starPath(Offset.zero, .4, inner: .5), _w);
void _dice(Canvas c) {
  for (final o in const [Offset(-.25, -.25), Offset(.25, -.25), Offset.zero, Offset(-.25, .25), Offset(.25, .25)]) c.drawCircle(o, .105, _w);
}

void _blocks(Canvas c) {
  for (final o in const [Offset(-.36, -.02), Offset(-.11, -.02), Offset(.14, -.02), Offset(-.11, -.27)]) c.drawRect(o & const Size(.22, .22), _w);
}

void _heartSign(Canvas c) => c.drawPath(
    Path()
      ..moveTo(0, .34)
      ..cubicTo(-.62, -.06, -.34, -.46, 0, -.18)
      ..cubicTo(.34, -.46, .62, -.06, 0, .34),
    _w);

// ---- Islands, each drawn from the back to the front ----

final _islands = <void Function(_Iso g)>[
  // meadow with a lookout rock
  (g) {
    g.shore(-3.4, -3.4, 6.8, 6.8);
    g.grass(-3.4, -3.4, 0, 6.8, 6.8, 1);
    g.rock(-3.2, -3.2, 1, 3, 2.8, 2.2);
    g.tile(-2.4, -2.5, 3.2, Pal.violet, _starSign);
    g.rock(.1, -3.1, 1, 2.4, 2.2, 1.1);
    g.tree(.8, -2.6, 2.1, 1.05);
    g.tree(-3, .3, 1, 1.25);
    g.tile(-.7, .1, 1, Pal.coral, _cross);
    g.tufts(2.1, -.2, 1);
    g.flower(2.6, 1, 1, Colors.white);
    g.flower(1.9, 1.5, 1, const Color(0xFFFF9CC2));
    g.tufts(-2.4, 2.4, 1);
    g.tree(1.9, 2, 1, .9);
    g.flower(.2, 2.7, 1, Colors.white);
  },
  // stairs of stone
  (g) {
    g.shore(-3.6, -2.8, 7, 6);
    g.grass(-3.6, -2.8, 0, 7, 6, .8);
    g.tree(-3.2, -2.5, .8, 1.2);
    g.rock(-1.4, -2.7, .8, 2.4, 2.4, 3);
    g.tile(-.9, -2.2, 3.8, Pal.sky, _dice);
    g.rock(1, -2.7, .8, 2.3, 2.4, 1.8);
    g.tile(1.5, -2.2, 2.6, Pal.go, _ring);
    g.tufts(-3, .2, .8);
    g.rock(-1.4, -.3, .8, 2.4, 2, .9);
    g.tree(-.7, .1, 1.7, 1);
    g.flower(-2.6, 2, .8, Colors.white);
    g.flower(-2, 2.5, .8, const Color(0xFFFFD75E));
    g.tufts(1.7, 1.6, .8);
    g.flower(2.6, .6, .8, const Color(0xFFFF9CC2));
  },
  // two hills
  (g) {
    g.shore(-3.2, -3.6, 6.6, 7);
    g.grass(-3.2, -3.6, 0, 6.6, 7, .9);
    g.grass(-3, -3.4, .9, 3.4, 3, 1.9);
    g.tile(-2.1, -2.7, 2.8, Pal.amber, _blocks);
    g.tree(-.8, -1.7, 2.8, .8);
    g.tree(1.7, -3, .9, 1.2);
    g.rock(.6, -1.4, .9, 2.5, 2.4, 1.4);
    g.tile(1.1, -.9, 2.3, Pal.pink, _heartSign);
    g.grass(-3, .8, .9, 2.4, 2.4, .9);
    g.tree(-2.5, 1.3, 1.8, 1.05);
    g.flower(.3, 2, .9, Colors.white);
    g.flower(1, 2.6, .9, const Color(0xFFFF9CC2));
    g.tufts(1.8, 1.8, .9);
  },
];
