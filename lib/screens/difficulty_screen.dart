import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../registry.dart' show liveDef;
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
  GameDef get g => liveDef(widget.def);

  Future<void> _play(Difficulty d, {bool two = false}) async {
    await Navigator.of(context).push(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => GameScreen(def: g, diff: d, twoPlayers: two),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
    if (mounted) setState(() {});
  }

  /// Keeps the white buttons apart from a picture with white parts below them.
  Widget ring(Widget button) => DecoratedBox(
      decoration: BoxDecoration(shape: BoxShape.circle, color: g.card), child: Padding(padding: const EdgeInsets.all(4), child: button));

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
                    final h = b.maxHeight - (g.wide ? 0 : 10);
                    return Center(child: ClipRect(child: CustomPaint(size: Size(g.wide ? double.infinity : h * .98, h), painter: PaintFn(g.picture))));
                  }),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ring(RoundIcon(Icons.chevron_left_rounded, () => Navigator.of(context).pop(), size: 50, tip: 'Back')),
                      const Spacer(),
                      ring(RoundIcon(Icons.question_mark_rounded, () => showHelp(context, g), size: 50, tip: 'How to play')),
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
              Label(g.endless ? (best > 0 ? 'Best $best' : 'No score yet') : (best > 0 ? 'Level $lv, best $best' : 'Level $lv'), size: 13.5, color: Colors.white, maxLines: 1),
            ]),
          ),
          Container(
            width: g.endless ? 62 : 116,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: g.endless
                ? Icon(Icons.all_inclusive_rounded, color: diffColor(d), size: 32)
                : FittedBox(child: WaveStrip(from: lv, color: Pal.slate, count: 4)),
          ),
        ]),
      ),
    );
  }
}

/// How to play, sliding up from the bottom.
Future<void> showHelp(BuildContext context, GameDef def) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      elevation: 0,
      barrierColor: alpha(Pal.slate, .6),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height * .88),
      builder: (_) => HelpSheet(def: def),
    );

class HelpSheet extends StatelessWidget {
  const HelpSheet({super.key, required this.def});
  final GameDef def;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 44, height: 5, decoration: BoxDecoration(color: alpha(Pal.slate, .2), borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 18),
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                    width: 104, height: 92, child: ColoredBox(color: def.card, child: CustomPaint(painter: PaintFn(def.picture)))),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Label('HOW TO PLAY', size: 13, color: Pal.plum),
                  const SizedBox(height: 3),
                  Label(def.title, size: 24, heavy: true, align: TextAlign.left, maxLines: 2),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            for (final (i, h) in def.howTo.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Pal.plum, shape: BoxShape.circle),
                      child: Label('${i + 1}', size: 13.5, color: Colors.white)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                        padding: const EdgeInsets.only(top: 2), child: Label(h, size: 16, bold: false, align: TextAlign.left)),
                  ),
                ]),
              ),
            const SizedBox(height: 16),
            SizedBox(
                width: double.infinity,
                child: PressButton(
                    color: Pal.go,
                    onTap: () => Navigator.of(context).pop(),
                    child: const Label('GOT IT', size: 18, heavy: true, color: Colors.white))),
          ]),
        ),
      );
}
