import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/cloud.dart';
import '../core/draw.dart';
import '../core/store.dart';
import 'ui.dart';

const _brown = Color(0xFFB8653D), _off = Color(0xFFD1D1D1);

/// Settings. Slides in from the left over the whole menu.
class MenuDrawer extends StatefulWidget {
  const MenuDrawer({super.key});

  @override
  State<MenuDrawer> createState() => _MenuDrawerState();
}

class _MenuDrawerState extends State<MenuDrawer> {
  bool _choices = false;

  @override
  void initState() {
    super.initState();
    Cloud.choicesNeeded().then((v) => v && mounted ? setState(() => _choices = true) : null);
  }

  Widget _name(String s) => Label(s, size: 21, heavy: true, align: TextAlign.left);

  Widget _switch(String s, bool v, void Function(bool) set) {
    void turn() {
      setState(() => set(!v));
      Sound.play(Sfx.select);
      Sound.buzz();
    }

    return Semantics(
      toggled: v,
      label: s,
      excludeSemantics: true,
      onTap: turn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: turn,
        child: SizedBox(height: 55, child: Row(children: [Expanded(child: _name(s)), _Toggle(v)])),
      ),
    );
  }

  Widget _button(IconData i, Color c, String s, VoidCallback onTap) => PressButton(
        onTap: onTap,
        radius: 14,
        padding: const EdgeInsets.fromLTRB(9, 10, 18, 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 38,
              height: 34,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(9), border: Border.all(color: Pal.page, width: 2.5)),
              child: Icon(i, color: Colors.white, size: 22)),
          const SizedBox(width: 11),
          Label(s, size: 18, heavy: true, color: Colors.white),
        ]),
      );

  Widget _link(String s, VoidCallback open) => Semantics(
        link: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Sound.play(Sfx.tap);
            open();
          },
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14), child: Label(s, size: 16, heavy: true, color: Pal.plum)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Drawer(
      width: MediaQuery.sizeOf(context).width,
      backgroundColor: Pal.page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      child: Column(children: [
        Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Pal.line, width: 4))),
          padding: EdgeInsets.fromLTRB(8, pad.top + 8, 27, 2),
          child: Row(children: [
            RoundIcon(Icons.chevron_left_rounded, () => Navigator.of(context).pop(), size: 44, tip: 'Back'),
            const Spacer(),
            const Label('SETTINGS', size: 22, black: true, color: _brown),
          ]),
        ),
        Expanded(
          child: CustomPaint(
            painter: PaintFn((c, s) => _scene(c, s, pad.bottom)),
            child: Column(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: ListView(padding: const EdgeInsets.fromLTRB(27, 30, 27, 16), children: [
                      _name('Volume'),
                      const SizedBox(height: 4),
                      _Volume(() => setState(() {})),
                      const SizedBox(height: 14),
                      _switch('Sound', Store.sound, (v) => Store.sound = v),
                      _switch('Music', Store.music, (v) {
                        Store.music = v;
                        Sound.syncMusic();
                      }),
                      _switch('Vibration', Store.haptic, (v) => Store.haptic = v),
                      const SizedBox(height: 18),
                      _name('Like the games?'),
                      const SizedBox(height: 10),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        _button(Icons.star_rounded, Pal.amber, 'Rate Us', Cloud.rate),
                        if (_choices) _button(Icons.tune_rounded, Pal.sky, 'Ad Choices', Cloud.showChoices),
                      ]),
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(12, 0, 12, pad.bottom + 46),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(children: [
                    const Label('Our', size: 16, heavy: true),
                    const SizedBox(width: 5),
                    _link('Terms', Cloud.openTerms),
                    const SizedBox(width: 5),
                    const Label('and', size: 16, heavy: true),
                    const SizedBox(width: 5),
                    _link('Privacy Policy', Cloud.openPrivacy),
                    const Label('.', size: 16, heavy: true),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Pale clouds, and hills with tufts of grass along the bottom.
void _scene(Canvas c, Size s, double bottom) {
  final w = s.width, ground = s.height - bottom - 40;
  void cloud(double x, double y, double r) {
    c.drawRRect(RRect.fromLTRBR(x - r * 2.1, y - r * .1, x + r * 2.1, y + r, Radius.circular(r)), fill(Colors.white));
    c.drawCircle(Offset(x - r * .5, y), r, fill(Colors.white));
    c.drawCircle(Offset(x + r * .8, y + r * .2), r * .75, fill(Colors.white));
  }

  cloud(w * .9, s.height * .36, 24);
  cloud(w * .04, s.height * .6, 27);
  final far = fill(const Color(0xFFFDE8D6)), near = fill(const Color(0xFFFCD7BE));
  c.save();
  c.clipRect(Offset.zero & s);
  for (final (x, r, h) in const [(.2, .3, 62.0), (.6, .34, 54.0), (1.0, .3, 72.0)]) {
    c.drawOval(Rect.fromCenter(center: Offset(w * x, ground), width: w * r * 2, height: h * 2), far);
  }
  c.drawRect(Rect.fromLTRB(0, ground, w, s.height), near);
  for (final (x, r) in const [(.08, 8.0), (.3, 13.0), (.52, 7.0), (.73, 9.0), (.88, 13.0)]) {
    final m = w * x;
    c.drawPath(
        Path()
          ..addPolygon([
            Offset(m - r, ground + 1), Offset(m - r, ground - r * .8), Offset(m - r * .45, ground - r * .45),
            Offset(m, ground - r * 1.25), Offset(m + r * .45, ground - r * .45), Offset(m + r, ground - r * .8), Offset(m + r, ground + 1),
          ], true),
        near);
  }
  c.restore();
}

/// Pill with a big knob: a tick when on, a cross when off.
class _Toggle extends StatelessWidget {
  const _Toggle(this.on);
  final bool on;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: on ? 1 : 0),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (_, t, __) => CustomPaint(
          size: const Size(74, 36),
          painter: PaintFn((c, s) {
            final r = s.height / 2;
            c.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r)), fill(Color.lerp(_off, const Color(0xFFE5BFD3), t)!));
            final tick = stroke(const Color(0xFFA86BB0).withValues(alpha: t), 4.6);
            c.drawPath(Path()..addPolygon([const Offset(12.5, 19), const Offset(18.5, 24.5), const Offset(27.5, 12.5)], false), tick);
            final cross = stroke(const Color(0xFF7F7F7F).withValues(alpha: 1 - t), 4.6);
            c.drawLine(const Offset(46.5, 12), const Offset(58.5, 24), cross);
            c.drawLine(const Offset(58.5, 12), const Offset(46.5, 24), cross);
            c.drawCircle(Offset(r + (s.width - 2 * r) * t, r), r, fill(Color.lerp(const Color(0xFF5F5F5F), Pal.plum, t)!));
          }, live: true),
        ),
      );
}

/// Loudness of effects and music together.
class _Volume extends StatelessWidget {
  const _Volume(this.changed);
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => SliderTheme(
        data: SliderThemeData(
          trackHeight: 14,
          padding: EdgeInsets.zero,
          activeTrackColor: Pal.rose,
          inactiveTrackColor: _off,
          thumbColor: Pal.plum,
          overlayColor: alpha(Pal.plum, .14),
          trackShape: const _Track(),
          thumbShape: const _Knob(),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
        ),
        child: Slider(
          value: Store.volume / 100,
          semanticFormatterCallback: (v) => '${(v * 100).round()} percent',
          onChanged: (v) {
            Store.volume = (v * 100).round();
            Sound.syncVolume();
            changed();
          },
          onChangeEnd: (_) => Sound.play(Sfx.select),
        ),
      );
}

const _knob = 18.0;

/// Track over the full width; the knob stays inside its ends.
class _Track extends SliderTrackShape {
  const _Track();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) =>
      Rect.fromCenter(
          center: offset + parentBox.size.center(Offset.zero), width: parentBox.size.width - 2 * _knob, height: sliderTheme.trackHeight!);

  @override
  void paint(PaintingContext context, Offset offset,
      {required RenderBox parentBox,
      required SliderThemeData sliderTheme,
      required Animation<double> enableAnimation,
      required Offset thumbCenter,
      Offset? secondaryOffset,
      bool isEnabled = false,
      bool isDiscrete = false,
      required TextDirection textDirection}) {
    final t = getPreferredRect(parentBox: parentBox, offset: offset, sliderTheme: sliderTheme), r = Radius.circular(t.height / 2);
    context.canvas
      ..drawRRect(RRect.fromLTRBR(t.left - _knob, t.top, t.right + _knob, t.bottom, r), fill(sliderTheme.inactiveTrackColor!))
      ..drawRRect(RRect.fromLTRBR(t.left - _knob, t.top, thumbCenter.dx, t.bottom, r), fill(sliderTheme.activeTrackColor!));
  }
}

class _Knob extends SliderComponentShape {
  const _Knob();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size.fromRadius(_knob);

  @override
  void paint(PaintingContext context, Offset center,
          {required Animation<double> activationAnimation,
          required Animation<double> enableAnimation,
          required bool isDiscrete,
          required TextPainter labelPainter,
          required RenderBox parentBox,
          required SliderThemeData sliderTheme,
          required TextDirection textDirection,
          required double value,
          required double textScaleFactor,
          required Size sizeWithOverflow}) =>
      context.canvas.drawCircle(center, _knob, fill(sliderTheme.thumbColor!));
}
