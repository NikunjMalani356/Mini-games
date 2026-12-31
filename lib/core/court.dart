import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'draw.dart';

/// The figures on the picture cards: 11 the jack, 12 the queen, 13 the king.
/// Every figure is drawn once, one unit wide around the origin, and then
/// replayed at the size that is needed.
final _figures = <int, ui.Picture>{};

const _line = Color(0xFF23264A), _gold = Color(0xFFFFC02E), _skin = Color(0xFFFFDBBD);
const _red = Color(0xFFE02D3F), _blue = Color(0xFF2C52C9), _pearl = Color(0xFFFFFFFF);

/// Paints figure [rank] of [suit] into [box], which is 1.17 times as high as
/// wide. [pip] paints the sign of a suit.
void court(Canvas c, Rect box, int rank, int suit, void Function(Canvas, Offset, double, int) pip) {
  final shot = _figures.putIfAbsent(rank * 4 + suit, () {
    final rec = ui.PictureRecorder(), k = Canvas(rec);
    k.clipRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 1, height: 1.17), const Radius.circular(.09)));
    k.drawRect(const Rect.fromLTRB(-1, -1, 1, 1), fill(suit.isOdd ? const Color(0xFFFFEFD2) : const Color(0xFFE4ECFF)));
    final main = suit.isOdd ? _red : _blue, other = suit.isOdd ? _blue : _red;
    switch (rank) {
      case 13:
        _king(k, main, other, suit, pip);
      case 12:
        _queen(k, main, other, suit, pip);
      default:
        _jack(k, main, other, suit, pip);
    }
    k.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 1, height: 1.17).deflate(.012), const Radius.circular(.085)), stroke(main, .024));
    return rec.endRecording();
  });
  c.save();
  c.translate(box.center.dx, box.center.dy);
  c.scale(box.width);
  c.drawPicture(shot);
  c.restore();
}

void _shape(Canvas c, Path p, Color col, [double line = .016]) {
  c.drawPath(p, fill(col));
  if (line > 0) c.drawPath(p, stroke(_line, line)..strokeJoin = StrokeJoin.round);
}

void _dot(Canvas c, double x, double y, double r, Color col, [double line = .014]) => _shape(c, Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)), col, line);

/// Runs [draw] for the left side and once more mirrored for the right side.
void _both(Canvas c, void Function(bool right) draw) {
  draw(false);
  c.save();
  c.scale(-1, 1);
  draw(true);
  c.restore();
}

void _head(Canvas c, double y, double w, double h) {
  _shape(c, Path()..addOval(Rect.fromCenter(center: Offset(0, y), width: w, height: h)), _skin);
  _both(c, (_) => c.drawCircle(Offset(-w * .3, y + h * .14), w * .13, fill(alpha(const Color(0xFFFF7F6E), .45))));
}

Path _shoulders(double top, double wide) => Path()
  ..moveTo(-.56, .66)
  ..lineTo(-wide, top + .17)
  ..quadraticBezierTo(-wide + .07, top + .05, -.13, top)
  ..lineTo(.13, top)
  ..quadraticBezierTo(wide - .07, top + .05, wide, top + .17)
  ..lineTo(.56, .66)
  ..close();

void _king(Canvas c, Color main, Color other, int suit, void Function(Canvas, Offset, double, int) pip) {
  final hair = suit.isOdd ? const Color(0xFF9A5A2B) : const Color(0xFF6B7190);
  _shape(c, _shoulders(.13, .46), main);
  // Folds of the robe.
  _both(c, (_) => c.drawLine(const Offset(-.33, .36), const Offset(-.37, .62), stroke(alpha(_line, .4), .016)));
  _shape(c, polygon(const [Offset(-.13, .2), Offset(.13, .2), Offset(.17, .66), Offset(-.17, .66)]), _gold);
  pip(c, const Offset(0, .475), .078, suit);
  // Ermine collar.
  _shape(
      c,
      Path()
        ..moveTo(-.38, .19)
        ..quadraticBezierTo(-.31, .37, 0, .385)
        ..quadraticBezierTo(.31, .37, .38, .19)
        ..quadraticBezierTo(.2, .1, .1, .09)
        ..lineTo(-.1, .09)
        ..quadraticBezierTo(-.2, .1, -.38, .19)
        ..close(),
      _pearl);
  for (final (x, y) in const [(-.29, .225), (-.2, .295), (.2, .295), (.29, .225), (-.09, .335), (.09, .335)]) {
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: .024, height: .048), fill(_line));
  }
  // Sword and hand.
  _shape(c, polygon(const [Offset(.335, .3), Offset(.335, -.44), Offset(.37, -.52), Offset(.405, -.44), Offset(.405, .3)]), const Color(0xFFDDE5F2));
  c.drawLine(const Offset(.37, -.43), const Offset(.37, .28), stroke(alpha(_line, .3), .012));
  _shape(c, polygon(const [Offset(.352, .3), Offset(.388, .3), Offset(.388, .52), Offset(.352, .52)]), const Color(0xFF8A4B22));
  rr(c, const Rect.fromLTRB(.262, .272, .478, .332), .03, _line);
  rr(c, const Rect.fromLTRB(.275, .285, .465, .32), .02, _gold);
  _dot(c, .37, .53, .032, _gold);
  _dot(c, .37, .425, .062, _skin);
  for (final y in const [.405, .435]) c.drawLine(Offset(.335, y), Offset(.4, y), stroke(alpha(_line, .55), .011));

  _both(
      c,
      (_) => _shape(
          c,
          Path()
            ..moveTo(-.06, -.3)
            ..quadraticBezierTo(-.3, -.24, -.25, -.07)
            ..quadraticBezierTo(-.33, .03, -.26, .1)
            ..quadraticBezierTo(-.2, .17, -.06, .1)
            ..close(),
          hair));
  _head(c, -.11, .31, .39);
  _shape(
      c,
      Path()
        ..moveTo(-.155, -.12)
        ..quadraticBezierTo(-.18, .11, -.085, .19)
        ..quadraticBezierTo(-.04, .27, 0, .28)
        ..quadraticBezierTo(.04, .27, .085, .19)
        ..quadraticBezierTo(.18, .11, .155, -.12)
        ..quadraticBezierTo(.12, -.02, .07, -.035)
        ..quadraticBezierTo(0, -.07, -.07, -.035)
        ..quadraticBezierTo(-.12, -.02, -.155, -.12)
        ..close(),
      hair);
  for (final x in const [-.05, 0.0, .05]) c.drawLine(Offset(x, .1), Offset(x * .7, .2), stroke(alpha(_line, .35), .012));
  c.drawOval(Rect.fromCenter(center: const Offset(0, .028), width: .085, height: .04), fill(const Color(0xFFC9303F)));
  _shape(
      c,
      Path()
        ..moveTo(0, -.04)
        ..quadraticBezierTo(-.07, -.075, -.145, .025)
        ..quadraticBezierTo(-.06, .035, 0, .0)
        ..quadraticBezierTo(.06, .035, .145, .025)
        ..quadraticBezierTo(.07, -.075, 0, -.04)
        ..close(),
      shade(hair, .22),
      .012);
  _both(c, (_) {
    c.drawCircle(const Offset(-.066, -.135), .023, fill(_line));
    c.drawLine(const Offset(-.105, -.185), const Offset(-.035, -.178), stroke(shade(hair, -.25), .026));
  });
  c.drawPath(Path()..moveTo(.004, -.14)..lineTo(-.022, -.07)..lineTo(.018, -.062), stroke(alpha(_line, .7), .013));

  _shape(
      c,
      Path()
        ..moveTo(-.17, -.3)
        ..quadraticBezierTo(-.2, -.5, 0, -.51)
        ..quadraticBezierTo(.2, -.5, .17, -.3)
        ..close(),
      other);
  _crown(c, .195, -.27, -.5, _gold);
  _dot(c, 0, -.318, .025, main, .01);
  _both(c, (_) => _dot(c, -.105, -.324, .019, other, .01));
}

/// A crown with five points over a band; [w] is half its width.
void _crown(Canvas c, double w, double base, double top, Color tips) {
  final h = base - top;
  _shape(
      c,
      Path()
        ..moveTo(-w, base)
        ..lineTo(-w * 1.22, top + h * .25)
        ..lineTo(-w * .66, base - h * .5)
        ..lineTo(-w * .5, top + h * .08)
        ..lineTo(-w * .22, base - h * .52)
        ..lineTo(0, top)
        ..lineTo(w * .22, base - h * .52)
        ..lineTo(w * .5, top + h * .08)
        ..lineTo(w * .66, base - h * .5)
        ..lineTo(w * 1.22, top + h * .25)
        ..lineTo(w, base)
        ..quadraticBezierTo(0, base - h * .16, -w, base)
        ..close(),
      _gold);
  for (final (x, y) in [(-1.22, .25), (-.5, .08), (0.0, 0.0), (.5, .08), (1.22, .25)]) _dot(c, x * w, top + h * y, .022, tips, .011);
}

void _queen(Canvas c, Color main, Color other, int suit, void Function(Canvas, Offset, double, int) pip) {
  final hair = suit.isOdd ? const Color(0xFFF2B33D) : const Color(0xFFA8452A);
  _shape(
      c,
      Path()
        ..moveTo(0, -.35)
        ..cubicTo(-.31, -.37, -.3, -.08, -.27, .08)
        ..cubicTo(-.25, .2, -.3, .3, -.2, .34)
        ..lineTo(.2, .34)
        ..cubicTo(.3, .3, .25, .2, .27, .08)
        ..cubicTo(.3, -.08, .31, -.37, 0, -.35)
        ..close(),
      hair);
  _shape(c, _shoulders(.16, .43), main);
  _both(c, (_) {
    // Puffed sleeves with gold bands.
    _shape(c, Path()..addOval(const Rect.fromLTRB(-.52, .27, -.27, .58)), other);
    c.drawPath(Path()..moveTo(-.47, .33)..quadraticBezierTo(-.38, .43, -.45, .55), stroke(_gold, .03));
    c.drawPath(Path()..moveTo(-.37, .29)..quadraticBezierTo(-.3, .42, -.36, .57), stroke(_gold, .03));
  });
  _shape(c, polygon(const [Offset(-.12, .32), Offset(.12, .32), Offset(.17, .66), Offset(-.17, .66)]), _pearl);
  pip(c, const Offset(0, .485), .08, suit);
  // Neck and neckline.
  _shape(
      c,
      Path()
        ..moveTo(-.055, .0)
        ..lineTo(-.06, .12)
        ..quadraticBezierTo(-.1, .16, -.2, .18)
        ..quadraticBezierTo(-.13, .35, 0, .355)
        ..quadraticBezierTo(.13, .35, .2, .18)
        ..quadraticBezierTo(.1, .16, .06, .12)
        ..lineTo(.055, .0)
        ..close(),
      _skin);
  c.drawPath(Path()..moveTo(-.2, .18)..quadraticBezierTo(-.13, .35, 0, .355)..quadraticBezierTo(.13, .35, .2, .18), stroke(_gold, .034));
  c.drawPath(Path()..moveTo(-.085, .145)..quadraticBezierTo(0, .25, .085, .145), stroke(_gold, .02));
  _dot(c, 0, .225, .027, other, .01);
  // Locks over the shoulders.
  _both(
      c,
      (_) => _shape(
          c,
          Path()
            ..moveTo(-.13, -.27)
            ..cubicTo(-.3, -.2, -.26, .02, -.28, .1)
            ..cubicTo(-.31, .19, -.33, .28, -.23, .33)
            ..cubicTo(-.14, .3, -.19, .2, -.155, .12)
            ..cubicTo(-.13, .05, -.13, -.02, -.12, -.1)
            ..close(),
          hair));
  _both(c, (_) => c.drawPath(Path()..moveTo(-.2, -.12)..cubicTo(-.22, .02, -.2, .12, -.24, .24), stroke(shade(hair, -.2), .014)));
  _head(c, -.115, .27, .35);
  _shape(
      c,
      Path()
        ..moveTo(0, -.27)
        ..quadraticBezierTo(-.05, -.18, -.135, -.12)
        ..quadraticBezierTo(-.17, -.3, 0, -.33)
        ..quadraticBezierTo(.17, -.3, .135, -.12)
        ..quadraticBezierTo(.05, -.18, 0, -.27)
        ..close(),
      hair);
  _both(c, (_) {
    c.drawOval(Rect.fromCenter(center: const Offset(-.06, -.112), width: .042, height: .05), fill(_line));
    c.drawCircle(const Offset(-.053, -.122), .008, fill(_pearl));
    c.drawPath(Path()..moveTo(-.103, -.138)..quadraticBezierTo(-.065, -.158, -.032, -.12), stroke(_line, .013));
    c.drawPath(Path()..moveTo(-.104, -.176)..quadraticBezierTo(-.075, -.205, -.03, -.17), stroke(shade(hair, -.35), .013));
    _dot(c, -.14, -.045, .018, _gold, .009);
  });
  c.drawPath(Path()..moveTo(0, -.09)..lineTo(-.012, -.055)..lineTo(.01, -.05), stroke(alpha(_line, .6), .011));
  c.drawPath(
      Path()
        ..moveTo(-.056, -.02)
        ..quadraticBezierTo(-.02, -.026, 0, -.012)
        ..quadraticBezierTo(.02, -.026, .056, -.02)
        ..quadraticBezierTo(0, .046, -.056, -.02)
        ..close(),
      fill(const Color(0xFFD81E3A)));
  _crown(c, .15, -.28, -.5, _pearl);
  _dot(c, 0, -.322, .021, other, .01);
  _both(c, (_) => _dot(c, -.08, -.323, .015, main, .009));
  // A rose in her hand.
  c.drawLine(const Offset(-.36, .3), const Offset(-.32, .6), stroke(const Color(0xFF1E8E45), .024));
  _shape(c, polygon(const [Offset(-.345, .4), Offset(-.45, .36), Offset(-.42, .45)]), const Color(0xFF2DB55D), .012);
  for (final (x, y) in const [(-.41, .26), (-.32, .26), (-.365, .3), (-.365, .21)]) _dot(c, x, y, .05, const Color(0xFFFF4F6D), .012);
  _dot(c, -.365, .255, .034, const Color(0xFFD81E3A), .01);
  _dot(c, -.325, .5, .052, _skin);
}

void _jack(Canvas c, Color main, Color other, int suit, void Function(Canvas, Offset, double, int) pip) {
  final hair = suit.isOdd ? const Color(0xFFE8A23A) : const Color(0xFF6A3B22);
  // A doublet with slashed sleeves and a tabard.
  _shape(c, _shoulders(.13, .44), main);
  _both(c, (_) {
    for (final x in const [-.42, -.34, -.26]) {
      c.drawPath(Path()..moveTo(x, .32)..quadraticBezierTo(x + .05, .44, x - .02, .6), stroke(_gold, .026));
    }
  });
  _shape(c, polygon(const [Offset(-.14, .2), Offset(.14, .2), Offset(.18, .66), Offset(-.18, .66)]), other);
  c.drawLine(const Offset(-.105, .22), const Offset(-.14, .62), stroke(_gold, .018));
  c.drawLine(const Offset(.105, .22), const Offset(.14, .62), stroke(_gold, .018));
  _dot(c, 0, .335, .022, _gold, .01);
  _dot(c, 0, .47, .088, _pearl);
  pip(c, const Offset(0, .474), .056, suit);

  // Halberd and hand.
  _shape(c, polygon(const [Offset(-.388, -.32), Offset(-.352, -.32), Offset(-.352, .66), Offset(-.388, .66)]), const Color(0xFF9A5A2B));
  _shape(c, polygon(const [Offset(-.37, -.55), Offset(-.335, -.4), Offset(-.352, -.3), Offset(-.388, -.3), Offset(-.405, -.4)]), const Color(0xFFDDE5F2));
  _shape(
      c,
      Path()
        ..moveTo(-.385, -.3)
        ..quadraticBezierTo(-.43, -.31, -.465, -.37)
        ..quadraticBezierTo(-.5, -.24, -.465, -.11)
        ..quadraticBezierTo(-.43, -.17, -.385, -.18)
        ..close(),
      const Color(0xFFDDE5F2));
  _shape(c, polygon(const [Offset(-.355, -.29), Offset(-.275, -.24), Offset(-.355, -.19)]), const Color(0xFFDDE5F2));
  _dot(c, -.37, .43, .062, _skin);
  for (final y in const [.41, .44]) c.drawLine(Offset(-.4, y), Offset(-.335, y), stroke(alpha(_line, .55), .011));

  // Neck and a wide white collar.
  _shape(c, polygon(const [Offset(-.06, .0), Offset(.06, .0), Offset(.07, .17), Offset(0, .23), Offset(-.07, .17)]), _skin);
  _both(
      c,
      (_) => _shape(
          c,
          Path()
            ..moveTo(0, .24)
            ..lineTo(-.065, .11)
            ..lineTo(-.2, .13)
            ..quadraticBezierTo(-.26, .2, -.25, .27)
            ..quadraticBezierTo(-.1, .33, 0, .24)
            ..close(),
          _pearl));

  // Hair to the chin, curled outwards.
  _both(
      c,
      (_) => _shape(
          c,
          Path()
            ..moveTo(-.05, -.27)
            ..quadraticBezierTo(-.25, -.27, -.225, -.06)
            ..quadraticBezierTo(-.215, .035, -.285, .045)
            ..quadraticBezierTo(-.25, .13, -.15, .105)
            ..quadraticBezierTo(-.09, .09, -.06, .05)
            ..close(),
          hair));
  _head(c, -.095, .28, .36);
  _shape(
      c,
      Path()
        ..moveTo(-.143, -.09)
        ..quadraticBezierTo(-.16, -.25, 0, -.27)
        ..quadraticBezierTo(.16, -.25, .143, -.09)
        ..quadraticBezierTo(.115, -.16, .06, -.185)
        ..quadraticBezierTo(-.03, -.15, -.143, -.09)
        ..close(),
      hair,
      .013);
  _both(c, (_) {
    c.drawOval(Rect.fromCenter(center: const Offset(-.062, -.085), width: .04, height: .05), fill(_line));
    c.drawCircle(const Offset(-.055, -.095), .008, fill(_pearl));
    c.drawPath(Path()..moveTo(-.1, -.135)..quadraticBezierTo(-.07, -.16, -.032, -.14), stroke(shade(hair, -.4), .019));
  });
  c.drawPath(Path()..moveTo(.002, -.09)..lineTo(-.018, -.03)..lineTo(.014, -.024), stroke(alpha(_line, .65), .012));
  c.drawPath(Path()..moveTo(-.052, .018)..quadraticBezierTo(0, .06, .056, .01), stroke(const Color(0xFFB8283A), .02));

  // A soft cap with a feather.
  _shape(
      c,
      Path()
        ..moveTo(-.19, -.215)
        ..cubicTo(-.33, -.33, -.24, -.47, -.04, -.455)
        ..cubicTo(.18, -.47, .29, -.35, .19, -.215)
        ..quadraticBezierTo(0, -.3, -.19, -.215)
        ..close(),
      other);
  c.drawPath(Path()..moveTo(-.09, -.4)..quadraticBezierTo(-.13, -.35, -.12, -.3), stroke(alpha(_line, .35), .013));
  c.drawPath(Path()..moveTo(-.01, -.41)..quadraticBezierTo(-.03, -.36, -.02, -.32), stroke(alpha(_line, .35), .013));
  _shape(
      c,
      Path()
        ..moveTo(-.2, -.18)
        ..quadraticBezierTo(0, -.27, .2, -.18)
        ..lineTo(.205, -.235)
        ..quadraticBezierTo(0, -.33, -.205, -.235)
        ..close(),
      _gold);
  _shape(
      c,
      Path()
        ..moveTo(.12, -.26)
        ..cubicTo(.14, -.47, .3, -.58, .45, -.47)
        ..cubicTo(.47, -.42, .46, -.36, .43, -.31)
        ..cubicTo(.36, -.36, .24, -.33, .12, -.26)
        ..close(),
      _pearl);
  c.drawPath(Path()..moveTo(.13, -.27)..cubicTo(.2, -.4, .3, -.45, .42, -.41), stroke(main, .018));
  for (final (x1, y1, x2, y2) in const [(.2, -.365, .2, -.44), (.27, -.415, .29, -.49), (.24, -.39, .3, -.36), (.33, -.43, .38, -.375)]) {
    c.drawLine(Offset(x1, y1), Offset(x2, y2), stroke(alpha(main, .7), .012));
  }
  _dot(c, .125, -.255, .034, main, .012);
}
