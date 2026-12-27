import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../registry.dart';
import 'difficulty_screen.dart';
import 'ui.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<void> _open(Widget w) async {
    Sound.play(Sfx.whoosh, volume: .6);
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
      body: Column(children: [
        Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Pal.line, width: 4))),
          padding: EdgeInsets.fromLTRB(8, MediaQuery.paddingOf(context).top + 8, 14, 10),
          child: Row(children: [
            Semantics(
              button: true,
              label: 'Settings',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Sound.play(Sfx.tap);
                  popSheet(context, (_) => const SettingsSheet());
                },
                child: const SizedBox(width: 52, height: 48, child: Center(child: MenuLines())),
              ),
            ),
            const Spacer(),
            _pill(Pal.plum, Colors.white, const Icon(Icons.star_rounded, color: Pal.sun, size: 25), '$done'),
            const SizedBox(width: 10),
            _pill(Pal.cream, Pal.slate, const CoinIcon(size: 25), '${Store.coins}'),
          ]),
        ),
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.fromLTRB(14, 18, 14, 24 + MediaQuery.paddingOf(context).bottom),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .765),
            itemCount: allGames.length,
            itemBuilder: (_, i) => DropIn(
                key: ValueKey(allGames[i].id),
                index: i < 8 ? i + 1 : 1,
                child: GameCard(allGames[i], () => _open(DifficultyScreen(def: allGames[i])))),
          ),
        ),
      ]),
    );
  }

  Widget _pill(Color bg, Color fg, Widget icon, String s) => Container(
        height: 44,
        padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
        child: Row(children: [icon, const SizedBox(width: 9), Label(s, size: 19, heavy: true, color: fg)]),
      );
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
        padding: const EdgeInsets.all(7),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: g.card,
            child: Stack(fit: StackFit.expand, children: [
              LayoutBuilder(
                builder: (_, b) => Padding(
                  padding: EdgeInsets.only(top: b.maxHeight * .315),
                  child: ClipRect(child: RepaintBoundary(child: CustomPaint(painter: PaintFn(g.picture)))),
                ),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(15, 14, 8, 0), child: Align(alignment: Alignment.topLeft, child: CardTitle(g.title, g.ink, size: 15.5))),
            ]),
          ),
        ),
      );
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
