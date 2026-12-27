import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import 'game_screen.dart';
import 'home_screen.dart';
import 'ui.dart';

/// Shown after the menu: the player picks a mode, then the game starts.
class DifficultyScreen extends StatefulWidget {
  const DifficultyScreen({super.key, required this.def});
  final GameDef def;

  @override
  State<DifficultyScreen> createState() => _DifficultyScreenState();
}

class _DifficultyScreenState extends State<DifficultyScreen> {
  GameDef get g => widget.def;

  Future<void> _play(Difficulty d, {bool two = false}) async {
    await Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => GameScreen(def: g, diff: d, twoPlayers: two),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Pal.page,
        body: Column(children: [
          Expanded(
            flex: 34,
            child: ColoredBox(
              color: g.card,
              child: SafeArea(
                bottom: false,
                child: Stack(fit: StackFit.expand, children: [
                  LayoutBuilder(builder: (_, b) {
                    final h = b.maxHeight - 10;
                    return Center(child: ClipRect(child: CustomPaint(size: Size(h * .98, h), painter: PaintFn(g.picture))));
                  }),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      RoundIcon(Icons.chevron_left_rounded, () => Navigator.of(context).pop(), size: 50, tip: 'Back'),
                      const Spacer(),
                      RoundIcon(Icons.question_mark_rounded, () => popSheet(context, (_) => HelpSheet(def: g)), size: 50, tip: 'How to play'),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          Expanded(
            flex: 66,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 12), children: [
                    Label(g.title.toUpperCase(), size: 25, heavy: true),
                    const SizedBox(height: 4),
                    Label(g.goal, size: 14.5, bold: false, color: alpha(Pal.slate, .75)),
                    const SizedBox(height: 16),
                    for (final d in Difficulty.values) DropIn(index: d.index, child: _card(d)),
                    if (g.twoPlayers)
                      DropIn(
                        index: 4,
                        child: PressButton(
                          color: Pal.plum,
                          radius: 20,
                          onTap: () => _play(Difficulty.medium, two: true),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(children: [
                              Icon(Icons.people_alt_rounded, color: Colors.white),
                              SizedBox(width: 10),
                              Label('2 PLAYERS, ONE PHONE', size: 16, heavy: true, color: Colors.white),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _card(Difficulty d) {
    final lv = Store.level(g.id, d);
    final best = Store.best(g.id, d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressButton(
        color: diffColor(d),
        radius: 20,
        padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
        sound: Sfx.select,
        onTap: () => _play(d),
        child: Row(children: [
          Icon(diffIcon(d), color: Colors.white, size: 32),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Label(d.label.toUpperCase(), size: 18, heavy: true, color: Colors.white)),
              const SizedBox(height: 2),
              Label(best > 0 ? 'Level $lv, best $best' : 'Level $lv', size: 13.5, color: Colors.white, maxLines: 1),
            ]),
          ),
          Container(
            width: 116,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: FittedBox(child: WaveStrip(from: lv, color: Pal.slate, count: 4)),
          ),
        ]),
      ),
    );
  }
}
