import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../registry.dart';
import 'difficulty_screen.dart';
import 'game_screen.dart';
import 'ui.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Shelf? _shelf;

  Future<void> _open(Widget w) async {
    Sound.play(Sfx.whoosh, volume: .6);
    await Navigator.of(context).push(slideRoute(w));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final games = [for (final g in allGames) if (_shelf == null || g.shelf == _shelf) g];
    final last = allGames.where((g) => g.id == Store.lastGame).firstOrNull;
    final w = MediaQuery.sizeOf(context).width;
    final cols = w > 900 ? 4 : (w > 600 ? 3 : 2);
    return Scaffold(
      backgroundColor: Pal.page,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 6),
            child: Row(children: [
              const Expanded(child: Label('Mini Games', size: 28, align: TextAlign.left)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                child: Row(children: [const CoinIcon(), const SizedBox(width: 6), Label('${Store.coins}', size: 17)]),
              ),
              const SizedBox(width: 10),
              RoundIcon(Icons.settings_rounded, () => popSheet(context, (_) => const SettingsSheet()), size: 42, tip: 'Settings'),
            ]),
          ),
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              children: [
                for (final s in [null, ...Shelf.values])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GestureDetector(
                      onTap: () {
                        Sound.play(Sfx.select);
                        setState(() => _shelf = s);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 17),
                        decoration:
                            BoxDecoration(color: s == _shelf ? Pal.ink : Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Label(s?.label ?? 'All games', size: 15, color: s == _shelf ? Colors.white : Pal.ink),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: CustomScrollView(
              key: ValueKey(_shelf),
              slivers: [
                if (_shelf == null && last != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                      child: DropIn(index: 0, child: _continueCard(last)),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, 14, 18, 24 + MediaQuery.paddingOf(context).bottom),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: .86),
                    itemCount: games.length,
                    itemBuilder: (_, i) => DropIn(
                        key: ValueKey('$_shelf${games[i].id}'),
                        index: i < 8 ? i + 1 : 1,
                        child: GameCard(games[i], () => _open(DifficultyScreen(def: games[i])))),
                  ),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _continueCard(GameDef g) {
    final d = Store.lastDiff;
    return PressButton(
      color: g.color,
      radius: 26,
      depth: 6,
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      onTap: () => _open(GameScreen(def: g, diff: d)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Label('Keep playing', size: 13, color: Colors.white),
            Label(g.title, size: 22, color: Colors.white, align: TextAlign.left, maxLines: 1),
            Label('${d.label}, level ${Store.level(g.id, d)}', size: 14, bold: false, color: Colors.white),
          ]),
        ),
        Container(
          width: 50,
          height: 50,
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: Icon(Icons.play_arrow_rounded, size: 36, color: shade(g.color, -.15)),
        ),
      ]),
    );
  }
}

class GameCard extends StatelessWidget {
  const GameCard(this.g, this.onTap, {super.key});
  final GameDef g;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = Store.cleared(g.id);
    return PressButton(
      onTap: onTap,
      color: Colors.white,
      radius: 26,
      depth: 6,
      padding: const EdgeInsets.all(7),
      child: Column(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox.expand(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: PaintFn((c, s) {
                    c.drawRect(
                        Offset.zero & s,
                        Paint()
                          ..shader = LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [shade(g.color, .18), g.color]).createShader(Offset.zero & s));
                    g.thumb(c, s);
                  }),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 7, 6, 3),
          child: Row(children: [
            Expanded(child: Label(g.title, size: 15.5, align: TextAlign.left, maxLines: 1)),
            if (n > 0) ...[
              const Icon(Icons.check_circle_rounded, size: 15, color: Pal.mint),
              const SizedBox(width: 2),
              Label('$n', size: 13, color: Pal.mint),
            ],
          ]),
        ),
      ]),
    );
  }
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
  const SettingsSheet({super.key});

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  Widget _row(IconData i, String s, bool v, void Function(bool) set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(i, color: Pal.primary),
          const SizedBox(width: 12),
          Expanded(child: Label(s, size: 17, align: TextAlign.left)),
          Switch(
              value: v,
              activeTrackColor: Pal.mint,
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
        const SizedBox(height: 16),
        SizedBox(
            width: double.infinity,
            child: PressButton(
                color: Pal.mint, onTap: () => Navigator.of(context).pop(), child: const Label('Done', size: 18, color: Colors.white))),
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
      Difficulty.easy => Pal.mint,
      Difficulty.medium => Pal.sky,
      Difficulty.hard => Pal.orange,
      Difficulty.expert => const Color(0xFF8E3BD1),
    };
