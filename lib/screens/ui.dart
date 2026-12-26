import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';

/// Chunky button that sinks when pressed.
class PressButton extends StatefulWidget {
  const PressButton(
      {super.key, required this.child, required this.onTap, this.color = Pal.primary, this.radius = 18, this.depth = 5,
      this.padding = const EdgeInsets.symmetric(horizontal: 22, vertical: 13), this.sound = Sfx.tap});

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final double radius, depth;
  final EdgeInsets padding;
  final Sfx sound;

  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final d = _down ? widget.depth - 1 : 0.0;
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          margin: EdgeInsets.only(top: d, bottom: widget.depth - d),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: on ? widget.color : shade(widget.color, .4),
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [BoxShadow(color: shade(widget.color, -.3), offset: Offset(0, widget.depth - d))],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class Label extends StatelessWidget {
  const Label(this.s, {super.key, this.size = 16, this.color = Pal.ink, this.bold = true, this.align = TextAlign.center, this.maxLines});
  final String s;
  final double size;
  final Color color;
  final bool bold;
  final TextAlign align;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(s,
      textAlign: align,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(
          fontFamily: 'Fredoka', fontSize: size, height: 1.15, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500));
}

class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, this.onTap, {super.key, this.size = 46, this.color = Colors.white, this.iconColor = Pal.ink, this.tip});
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
          depth: 3,
          padding: EdgeInsets.zero,
          child: SizedBox(width: size, height: size, child: Icon(icon, color: iconColor, size: size * .56)),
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
  c.drawCircle(p, r, fill(const Color(0xFFE59A12)));
  c.drawCircle(p, r * .82, fill(Pal.sun));
  c.drawPath(starPath(p, r * .52), fill(const Color(0xFFE59A12)));
}

/// Painter from a closure.
class PaintFn extends CustomPainter {
  PaintFn(this.f, {super.repaint, this.live = false});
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

Future<T?> popSheet<T>(BuildContext context, WidgetBuilder b) => showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: alpha(Pal.ink, .6),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (c, _, __) => b(c),
      transitionBuilder: (_, a, __, child) =>
          Opacity(opacity: easeOut(a.value * 1.5), child: Transform.scale(scale: .7 + .3 * backOut(a.value), child: child)),
    );
