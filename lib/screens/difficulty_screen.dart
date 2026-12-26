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
            flex: 32,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
              child: Stack(fit: StackFit.expand, children: [
                CustomPaint(
                    painter: PaintFn((c, s) {
                  c.drawRect(
                      Offset.zero & s,
                      Paint()
                        ..shader = LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [shade(g.color, .18), g.color]).createShader(Offset.zero & s));
                  final top = MediaQuery.paddingOf(context).top;
                  final h = s.height - top - 8, w = h * .95;
                  c.translate((s.width - w) / 2, top + 4);
                  g.thumb(c, Size(w, h));
                })),
                SafeArea(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        RoundIcon(Icons.arrow_back_rounded, () => Navigator.of(context).pop(), tip: 'Back'),
                        const Spacer(),
                        RoundIcon(Icons.question_mark_rounded, () => popSheet(context, (_) => HelpSheet(def: g)), tip: 'How to play'),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          Expanded(
            flex: 68,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 12), children: [
                    Label(g.title, size: 30),
                    Label(g.goal, size: 16, bold: false, color: alpha(Pal.ink, .7)),
                    const SizedBox(height: 14),
                    for (final d in Difficulty.values) DropIn(index: d.index, child: _card(d)),
                    if (g.twoPlayers)
                      DropIn(
                        index: 4,
                        child: PressButton(
                          color: Pal.ink,
                          radius: 22,
                          onTap: () => _play(Difficulty.medium, two: true),
                          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.people_alt_rounded, color: Colors.white),
                            SizedBox(width: 10),
                            Label('2 players, one phone', size: 18, color: Colors.white),
                          ]),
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
    final col = diffColor(d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: PressButton(
        color: Colors.white,
        radius: 24,
        padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
        sound: Sfx.select,
        onTap: () => _play(d),
        child: Row(children: [
          Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(16)),
              child: Icon(diffIcon(d), color: Colors.white, size: 29)),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Label(d.label, size: 19),
              Label(best > 0 ? 'Level $lv, best $best' : 'Level $lv', size: 14, bold: false, color: alpha(Pal.ink, .65)),
            ]),
          ),
          SizedBox(width: 118, child: FittedBox(child: WaveStrip(from: lv, color: col, count: 4))),
        ]),
      ),
    );
  }
}
