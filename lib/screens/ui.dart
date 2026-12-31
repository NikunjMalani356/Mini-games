import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/fonts.dart';

/// Flat button that shrinks a little when pressed.
class PressButton extends StatefulWidget {
  const PressButton(
      {super.key, required this.child, required this.onTap, this.color = Pal.plum, this.radius = 18,
      this.padding = const EdgeInsets.symmetric(horizontal: 22, vertical: 15), this.sound = Sfx.tap, this.shadow});

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final double radius;
  final EdgeInsets padding;
  final Sfx sound;
  final List<BoxShadow>? shadow;

  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: on
            ? () {
                Sound.play(widget.sound);
                Sound.buzz();
                widget.onTap!();
              }
            : null,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 90),
          scale: _down ? .95 : 1,
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(widget.radius), boxShadow: widget.shadow),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class Label extends StatelessWidget {
  const Label(this.s, {super.key, this.size = 16, this.color = Pal.slate, this.bold = true, this.heavy = false, this.black = false, this.align = TextAlign.center, this.maxLines});
  final String s;
  final double size;
  final Color color;
  final bool bold, heavy, black;
  final TextAlign align;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final weight = black ? FontWeight.w900 : (heavy ? FontWeight.w800 : (bold ? FontWeight.w700 : FontWeight.w500));
    return Text(s,
        textAlign: align,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: TextStyle(fontFamily: Fonts.family(weight), fontSize: size, height: 1.15, letterSpacing: 0, color: color, fontWeight: weight));
  }
}

class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, this.onTap, {super.key, this.size = 46, this.color = Colors.white, this.iconColor = Pal.rose, this.tip});
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color color, iconColor;
  final String? tip;

  @override
  Widget build(BuildContext context) => Semantics(
        label: tip,
        child: PressButton(
          onTap: onTap,
          color: color,
          radius: size / 2,
          padding: EdgeInsets.zero,
          child: SizedBox(width: size, height: size, child: icon == Icons.chevron_left_rounded
                  ? CustomPaint(painter: PaintFn((c, s) {
                      final m = s.center(Offset.zero), r = s.width * .15;
                      c.drawPath(Path()..addPolygon([m + Offset(r * .45, -r), m + Offset(-r * .55, 0), m + Offset(r * .45, r)], false),
                          stroke(iconColor, s.width * .095));
                    }))
                  : Icon(icon, color: iconColor, size: size * .62)),
        ),
      );
}

class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: PaintFn((c, s) => paintCoin(c, s.center(Offset.zero), s.width / 2)));
}

void paintCoin(Canvas c, Offset p, double r) {
  c.drawCircle(p, r, fill(Pal.slate));
  c.drawCircle(p, r * .84, fill(Pal.sun));
  c.drawPath(starPath(p, r * .5), fill(Pal.slate));
}

/// Painter from a closure.
class PaintFn extends CustomPainter {
  PaintFn(this.f, {Listenable? repaint, this.live = false})
      : super(repaint: repaint == null ? Fonts.changed : Listenable.merge([repaint, Fonts.changed]));
  final void Function(Canvas c, Size s) f;
  final bool live;

  @override
  void paint(Canvas canvas, Size size) => f(canvas, size);
  @override
  bool shouldRepaint(PaintFn old) => live;
}

/// Drops and fades its child in, a little later for each [index].
class DropIn extends StatelessWidget {
  const DropIn({super.key, required this.index, required this.child, this.from = 40});
  final int index;
  final Widget child;
  final double from;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 380 + 60 * index.clamp(0, 9)),
        curve: Interval((60 * index.clamp(0, 9)) / (380 + 60 * index.clamp(0, 9)), 1),
        child: child,
        builder: (_, t, child) => Opacity(
          opacity: easeOut(t),
          child: Transform.translate(offset: Offset(0, from * (1 - backOut(t))), child: child),
        ),
      );
}

class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Container(
              margin: const EdgeInsets.all(26),
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
              child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: children)),
            ),
          ),
        ),
      );
}

Future<T?> popSheet<T>(BuildContext context, WidgetBuilder b, {bool dismissible = true}) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierLabel: 'Close',
      barrierColor: alpha(Pal.slate, .6),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (c, _, __) => b(c),
      transitionBuilder: (_, a, __, child) =>
          Opacity(opacity: easeOut(a.value * 1.5), child: Transform.scale(scale: .7 + .3 * backOut(a.value), child: child)),
    );

/// Uppercase name with a short bar under it, as on the menu cards.
class CardTitle extends StatelessWidget {
  const CardTitle(this.s, this.color, {super.key, this.size = 16.5});
  final String s;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Label(s.toUpperCase(), size: size, black: true, color: color, align: TextAlign.left, maxLines: 2),
        SizedBox(height: size * .34),
        Container(width: size * 3.3, height: size * .2, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size))),
      ]);
}
