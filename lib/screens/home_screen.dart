import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/cloud.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../registry.dart';
import 'difficulty_screen.dart';
import 'menu_drawer.dart';
import 'ui.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    Cloud.update().then((u) => u != null && mounted ? _offer(u) : null);
  }

  void _offer(AppUpdate u) => popSheet<void>(
      context,
      (c) => PopScope(
            canPop: !u.force,
            child: Sheet(children: [
              const Icon(Icons.system_update_rounded, size: 52, color: Pal.plum),
              const SizedBox(height: 8),
              Label(u.title, size: 24, heavy: true),
              const SizedBox(height: 8),
              Label(u.message, size: 16, bold: false),
              if (u.news.isNotEmpty) ...[const SizedBox(height: 10), Label(u.news, size: 15, bold: false, align: TextAlign.left)],
              const SizedBox(height: 18),
              SizedBox(
                  width: double.infinity,
                  child: PressButton(color: Pal.go, onTap: u.open, child: const Label('UPDATE', size: 18, heavy: true, color: Colors.white))),
              if (!u.force) TextButton(onPressed: () => Navigator.of(c).pop(), child: Label('Later', size: 15, color: alpha(Pal.slate, .6))),
            ]),
          ),
      dismissible: !u.force);

  Future<void> _open(Widget w) async {
    await Navigator.of(context).push(slideRoute(w));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = w > 900 ? 4 : (w > 600 ? 3 : 2);
    final done = allGames.fold(0, (s, g) => s + Store.cleared(g.id));
    return Scaffold(
      backgroundColor: Pal.page,
      drawer: const MenuDrawer(),
      drawerEnableOpenDragGesture: false,
      body: Column(children: [
        Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Pal.line, width: 4))),
          padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 8, 14, 2),
          child: Row(children: [
            Semantics(
              button: true,
              label: 'Menu',
              child: Builder(
                builder: (c) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Sound.play(Sfx.tap);
                    Scaffold.of(c).openDrawer();
                  },
                  child: const SizedBox(width: 52, height: 44, child: Center(child: MenuLines())),
                ),
              ),
            ),
            const Spacer(),
            Counter('$done', _star, 'Levels cleared'),
            const SizedBox(width: 8),
            Counter('${Store.coins}', _coin, 'Coins'),
          ]),
        ),
        Expanded(
          child: GridView.builder(
            // Bigger cards have more sticking out of them.
            padding: EdgeInsets.fromLTRB(cols > 2 ? 20 : 14, 18, cols > 2 ? 20 : 14, 24 + MediaQuery.paddingOf(context).bottom),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, mainAxisSpacing: cols > 2 ? 24 : 16, crossAxisSpacing: cols > 2 ? 20 : 12, childAspectRatio: .765),
            itemCount: menuGames.length,
            itemBuilder: (_, i) => DropIn(
                key: ValueKey(menuGames[i].id),
                index: i < 8 ? i + 1 : 1,
                child: GameCard(menuGames[i], () => _open(DifficultyScreen(def: menuGames[i])))),
          ),
        ),
      ]),
    );
  }
}

/// White capsule with a black line round it and a white rim outside.
class Capsule extends StatelessWidget {
  const Capsule({super.key, required this.width, required this.child});
  final double width;
  final Widget child;
  static const height = 30.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: PaintFn((c, s) {
          RRect at(double d) => RRect.fromRectAndRadius((Offset.zero & s).deflate(d), Radius.circular(s.height));
          c.drawRRect(at(0), fill(Colors.white));
          c.drawRRect(at(2), fill(Colors.black));
          c.drawRRect(at(4.5), fill(const Color(0xFFACB2BF)));
          c.save();
          c.clipRRect(at(4.5));
          c.drawRRect(at(4.5).shift(const Offset(0, -2)), fill(Colors.white));
          c.drawRect(Rect.fromLTRB(4.5, 4.5, s.width - 4.5, s.height / 2), fill(Colors.white));
          c.restore();
        }),
        child: SizedBox(width: width, height: height, child: child),
      );
}

/// A number in a capsule, with its picture standing over the right end.
class Counter extends StatelessWidget {
  const Counter(this.value, this.picture, this.name, {super.key});
  final String value, name;
  final void Function(Canvas c, Size s) picture;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$name: $value',
        excludeSemantics: true,
        child: SizedBox(
          width: 94,
          height: 44,
          child: Stack(alignment: Alignment.centerLeft, children: [
            Capsule(
              width: 86,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 29, 1),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Label(value, size: 15.5, black: true, color: const Color(0xFF8495B0))),
                ),
              ),
            ),
            Align(alignment: Alignment.centerRight, child: CustomPaint(size: const Size.square(35), painter: PaintFn(picture))),
          ]),
        ),
      );
}

const _edge = Color(0xFF33364A);

/// Dark outline, a lit face and a deeper lower edge.
void _badge(Canvas c, Path shape, Color face, Color low) {
  c.drawPath(shape, stroke(_edge, 6)..strokeJoin = StrokeJoin.round);
  c.drawPath(shape, fill(low));
  c.save();
  c.clipPath(shape);
  c.drawPath(shape.shift(const Offset(0, -3.3)), fill(face));
  c.restore();
}

void _star(Canvas c, Size s) =>
    _badge(c, starPath(s.center(const Offset(0, 1)), s.width * .42, inner: .56), Pal.sun, const Color(0xFFF08A1E));

void _coin(Canvas c, Size s) {
  final m = s.center(Offset.zero);
  _badge(c, Path()..addOval(Rect.fromCircle(center: m, radius: s.width * .4)), Pal.sun, const Color(0xFFE08A12));
  c.drawCircle(m.translate(0, -2), s.width * .28, fill(const Color(0xFFFFE07A)));
  c.drawPath(starPath(m.translate(0, -2), s.width * .2, inner: .5), fill(const Color(0xFFE08A12)));
}

/// Three bars of the settings button.
class MenuLines extends StatelessWidget {
  const MenuLines({super.key});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, w) in const [34.0, 22.0].indexed)
          Container(
              margin: EdgeInsets.only(top: i == 0 ? 0 : 7),
              width: w,
              height: 4.5,
              decoration: BoxDecoration(color: Pal.rose, borderRadius: BorderRadius.circular(4))),
      ]);
}

class GameCard extends StatelessWidget {
  const GameCard(this.g, this.onTap, {super.key});
  final GameDef g;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressButton(
        onTap: onTap,
        color: Colors.white,
        radius: 30,
        padding: const EdgeInsets.all(4.5),
        shadow: const [BoxShadow(color: Color(0x4D8A5A34), offset: Offset(0, 4), blurRadius: 6)],
        child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(25.5),
            child: ColoredBox(color: g.card, child: _part(ClipRect(child: RepaintBoundary(child: CustomPaint(painter: PaintFn(g.pictureBack)))))),
          ),
          // The front of the picture stands out over the white frame.
          if (g.pops) IgnorePointer(child: _part(RepaintBoundary(child: CustomPaint(painter: PaintFn(g.pictureFront))))),
          Padding(padding: const EdgeInsets.fromLTRB(16, 15, 12, 0), child: Align(alignment: Alignment.topLeft, child: CardTitle(g.title, g.ink, size: 15.5))),
        ]),
      );

  /// The picture lies below the title.
  Widget _part(Widget picture) =>
      LayoutBuilder(builder: (_, b) => Padding(padding: EdgeInsets.only(top: b.maxHeight * .315), child: picture));
}

Route<void> slideRoute(Widget w) => PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => w,
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: SlideTransition(
            position: Tween(begin: const Offset(0, .12), end: Offset.zero)
                .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: child),
      ),
    );

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({super.key, this.extra = const []});

  /// More rows above the button, such as the actions of a running game.
  final List<Widget> extra;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  bool _choices = false;

  @override
  void initState() {
    super.initState();
    Cloud.choicesNeeded().then((v) => v && mounted ? setState(() => _choices = true) : null);
  }

  Widget _link(String s, VoidCallback f) => TextButton(
      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(48, 40)),
      onPressed: f,
      child: Label(s, size: 13.5, color: Pal.plum));

  Widget _row(IconData i, String s, bool v, void Function(bool) set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(i, color: Pal.rose),
          const SizedBox(width: 12),
          Expanded(child: Label(s, size: 17, align: TextAlign.left)),
          Switch(
              value: v,
              activeTrackColor: Pal.plum,
              onChanged: (x) {
                setState(() => set(x));
                Sound.play(Sfx.select);
              }),
        ]),
      );

  @override
  Widget build(BuildContext context) => Sheet(children: [
        const Label('Settings', size: 24),
        const SizedBox(height: 14),
        _row(Icons.volume_up_rounded, 'Sound effects', Store.sound, (v) => Store.sound = v),
        _row(Icons.music_note_rounded, 'Music', Store.music, (v) {
          Store.music = v;
          Sound.syncMusic();
        }),
        _row(Icons.vibration_rounded, 'Vibration', Store.haptic, (v) => Store.haptic = v),
        ...widget.extra,
        const SizedBox(height: 16),
        SizedBox(
            width: double.infinity,
            child: PressButton(
                color: Pal.go, onTap: () => Navigator.of(context).pop(), child: const Label('DONE', size: 18, color: Colors.white))),
        const SizedBox(height: 6),
        Wrap(alignment: WrapAlignment.center, children: [
          _link('Privacy Policy', Cloud.openPrivacy),
          _link('Terms', Cloud.openTerms),
          if (_choices) _link('Ad choices', Cloud.showChoices),
        ]),
      ]);
}

/// Level badge used on the difficulty cards.
IconData diffIcon(Difficulty d) => switch (d) {
      Difficulty.easy => Icons.wb_sunny_rounded,
      Difficulty.medium => Icons.bolt_rounded,
      Difficulty.hard => Icons.local_fire_department_rounded,
      Difficulty.expert => Icons.diamond_rounded,
    };

Color diffColor(Difficulty d) => switch (d) {
      Difficulty.easy => const Color(0xFF44AB58),
      Difficulty.medium => const Color(0xFF267EC5),
      Difficulty.hard => const Color(0xFFF08A3C),
      Difficulty.expert => const Color(0xFF915998),
    };
