import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pictures of the planes of Sky Dodge. They were made in 3D with real
/// materials: painted metal with rivets and scratches, glass and hot steel.
///
/// Each plane has one large picture for choosing it and one sheet for flying:
/// [_turns] directions side by side, in five leans. So the sun always comes
/// from the same side of the sky, whatever way the plane flies.
class SkyArt {
  static const names = ['raven', 'swift', 'falcon', 'ray', 'comet', 'saucer'];

  /// Half the width of a picture, when half the width of a plane is 1.
  static const _reach = [1.16, 1.24, 1.3, 1.3, 1.34, 1.1];
  static const _turns = 32, _cols = 16, _cell = 160.0;

  /// The lean at the outer pictures, in radians.
  static const lean = 38 * pi / 180;

  static final _large = <int, ui.Image>{};
  static ui.Image? _card, _sheet, _missiles, _missileCard;
  static int _sheetOf = -1, _wanted = -1;
  static Object? _user;

  /// How much of the large pictures is there, from 0 to 1.
  static double get loaded => min(1, (_large.length + [_card, _missiles, _missileCard].nonNulls.length) / (names.length + 3));

  static bool _begun = false;

  /// Loads the large pictures. Safe to call again.
  static Future<void> init() async {
    if (_begun) return;
    _begun = true;
    await Future.wait([
      _read('card').then((i) => _card = i),
      _read('missiles').then((i) => _missiles = i),
      _read('missile_card').then((i) => _missileCard = i),
      for (var n = 0; n < names.length; n++) _read(names[n]).then((i) => i == null ? null : _large[n] = i),
    ]);
  }

  static Future<ui.Image?> _read(String name) async {
    try {
      final data = await rootBundle.load('assets/planes/$name.webp');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return image;
    } catch (_) {
      return null; // The drawn plane takes its place.
    }
  }

  /// Gets the sheet of plane [n] ready. Only one is kept in memory.
  static Future<void> fly(int n, Object user) async {
    _user = user;
    if (_wanted == n) return;
    _wanted = n;
    final image = await _read('${names[n]}_fly');
    if (_wanted != n) return image?.dispose();
    if (image == null) return;
    _sheet?.dispose();
    _sheet = image;
    _sheetOf = n;
  }

  /// Frees the sheet when the game that used it last closes.
  static void rest(Object user) {
    if (_user != user) return;
    _wanted = _sheetOf = -1;
    _sheet?.dispose();
    _sheet = null;
  }

  static Paint _ink(double show) => Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(255, 255, 255, show);

  /// Draws plane [n] at the origin, where up is the nose. False if its picture
  /// is not there.
  static bool large(Canvas c, int n, double r, {double show = 1}) => _whole(c, _large[n], r * _reach[n], show);

  /// The first plane as on its card, turned to the right already.
  static bool card(Canvas c, double r) => _whole(c, _card, r * _reach[0], 1);

  static bool _whole(Canvas c, ui.Image? i, double r, double show) {
    if (i == null) return false;
    c.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), Rect.fromCircle(center: Offset.zero, radius: r), _ink(show));
    return true;
  }

  /// Draws plane [n] at the origin, flying towards [turn] (0 is up), with its
  /// wings leaning by [bank] from -1 to 1. Do not turn the canvas before.
  static bool flying(Canvas c, int n, double r, double turn, double bank, {double show = 1}) {
    final sheet = _sheet;
    if (sheet == null || _sheetOf != n) return false;
    const step = 2 * pi / _turns;
    final t = turn / step, k = t.floor(), fk = t - k, l = (bank.clamp(-1.0, 1.0) + 1) * 2, row = min(3, l.floor()), fl = l - row, q = r * _reach[n];
    // The four nearest pictures melt into each other, so that the light glides.
    void one(int way, int lean, double show) {
      if (show < .02) return;
      final i = lean * _turns + way % _turns;
      c.save();
      c.rotate(turn - way * step);
      c.drawImageRect(
        sheet,
        Rect.fromLTWH((i % _cols) * _cell, (i ~/ _cols) * _cell, _cell, _cell).deflate(.5),
        Rect.fromCircle(center: Offset.zero, radius: q),
        _ink(show),
      );
      c.restore();
    }

    void all() {
      one(k, row, 1);
      one(k + 1, row, fk);
      one(k, row + 1, fl * (1 - fk) / max(.01, 1 - fl * fk));
      one(k + 1, row + 1, fl * fk);
    }

    if (show < 1) c.saveLayer(Rect.fromCircle(center: Offset.zero, radius: q * 1.5), Paint()..color = Color.fromRGBO(0, 0, 0, show));
    all();
    if (show < 1) c.restore();
    return true;
  }

  // ---- Missiles: one row for each sort, [_turns] directions side by side ----

  /// Half a picture, in the units of the drawn missile (it is 10 long).
  static const _missileReach = 6.6, _missileCell = 80.0;

  /// Draws a missile of [sort] at the origin, flying towards [a] (0 is right).
  /// [light] from 0 to 1 makes it paler, for a dark sky.
  static bool missile(Canvas c, int sort, double u, double a, {double show = 1, double light = 0}) {
    final sheet = _missiles;
    if (sheet == null) return false;
    const step = 2 * pi / _turns;
    final turn = a + pi / 2, k = (turn / step).round();
    final ink = _ink(show);
    if (light > .01) ink.colorFilter = ColorFilter.mode(Color.fromRGBO(255, 255, 255, light), BlendMode.srcATop);
    c.save();
    c.rotate(turn - k * step);
    c.drawImageRect(
      sheet,
      Rect.fromLTWH(k % _turns * _missileCell, sort * _missileCell, _missileCell, _missileCell).deflate(.5),
      Rect.fromCircle(center: Offset.zero, radius: _missileReach * u),
      ink,
    );
    c.restore();
    return true;
  }

  /// One of the two missiles on the card, turned already.
  static bool missileCard(Canvas c, int which, double u) {
    final i = _missileCard;
    if (i == null) return false;
    final h = i.height.toDouble();
    c.drawImageRect(i, Rect.fromLTWH(h * which, 0, h, h), Rect.fromCircle(center: Offset.zero, radius: _missileReach * u), _ink(1));
    return true;
  }

  // ---- What moves: fire and the propeller ----

  /// Where the engines end: x, y, width and length of the fire.
  static const _engines = <List<(double, double, double, double)>>[
    [(-.2, .28, .052, .42), (.2, .28, .052, .42)],
    [],
    [(0, .80, .10, .70)],
    [(-.25, .43, .05, .45), (.25, .43, .05, .45)],
    [(0, .82, .15, .80), (-.3, .78, .036, .30), (.3, .78, .036, .30)],
    [],
  ];

  static final _flame = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 1), const [Color(0xF2FFF7D6), Color(0xE6FFC94A), Color(0xC8FF7A1A), Color(0x00F23A10)], const [0, .22, .6, 1]);
  static final _heart = Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 1), const [Color(0xFFFFFFFF), Color(0xB0BFE6FF), Color(0x00FFE9A8)], const [0, .5, 1]);
  static final _tongue = Path()
    ..moveTo(-.8, 0)
    ..cubicTo(-1.25, .28, -.55, .7, 0, 1)
    ..cubicTo(.55, .7, 1.25, .28, .8, 0)
    ..close();

  /// Fire of the engines. Goes under the plane, in its own view: nose up.
  static void fire(Canvas c, int n, double r, double time, {double bank = 0, double power = 1}) {
    final wide = cos(bank * lean);
    for (final (x, y, w, l) in _engines[n]) {
      final flicker = 1 + .12 * sin(time * 47 + x * 9) + .07 * sin(time * 83 + x * 5);
      for (final (paint, kw, kl) in [(_flame, 1.0, 1.0), (_heart, .5, .5)]) {
        c.save();
        c.translate(x * wide * r, y * r);
        c.scale(w * kw * r, l * kl * power * flicker * r);
        c.drawPath(_tongue, paint);
        c.restore();
      }
    }
  }

  /// The turning propeller of the second plane, a blurred disc seen from above.
  static void blades(Canvas c, int n, double r, double time, {double bank = 0}) {
    if (n != 1) return;
    final y = -1.0 * r, w = .5 * r * cos(bank * lean), h = .035 * r;
    c.drawOval(Rect.fromCenter(center: Offset(0, y), width: w * 2, height: h * 2), Paint()..color = const Color(0x40403A36));
    final s = cos(time * 61).abs() * .5 + .5;
    for (final d in const [-1.0, 1.0]) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(min(0.0, d * w * s), y - h * .8, max(0.0, d * w * s), y + h * .8), Radius.circular(h)),
        Paint()..color = const Color(0x99654A33),
      );
      c.drawRect(Rect.fromCenter(center: Offset(d * w * s * .93, y), width: w * .1, height: h * 1.5), Paint()..color = const Color(0xCCF2C037));
    }
  }
}
