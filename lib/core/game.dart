import 'dart:math';
import 'package:flutter/material.dart';
import 'audio.dart';
import 'draw.dart';
import 'fx.dart';
import 'level.dart';

/// Static description of one game in the collection.
class GameDef {
  const GameDef({
    required this.id,
    required this.title,
    required this.color,
    required this.card,
    required this.ink,
    required this.goal,
    required this.howTo,
    required this.create,
    required this.thumb,
    this.twoPlayers = false,
    this.wide = false,
    this.pops = false,
    this.endless = false,
    this.pointsPerCoin = 4,
  });

  final String id, title, goal;

  /// Main color inside the game.
  final Color color;

  /// Menu card and the title on it.
  final Color card, ink;
  final List<String> howTo;
  final MiniGame Function() create;
  final void Function(Canvas c, Size s) thumb;

  /// Does the picture have its own background that should reach every edge?
  final bool wide;

  /// Does the picture have a front part that sticks out of the menu card?
  final bool pops;

  /// No levels: one run goes on until it is lost, and only the best score counts.
  final bool endless;

  /// How many points of an endless run earn one coin.
  final int pointsPerCoin;

  /// The menu picture in plain flat colors.
  void picture(Canvas c, Size s) => _draw(c, s, Art.whole);

  /// The same picture in two parts, for the menu card and for over its frame.
  void pictureBack(Canvas c, Size s) => _draw(c, s, pops ? Art.back : Art.whole);
  void pictureFront(Canvas c, Size s) {
    if (pops) _draw(c, s, Art.front);
  }

  void _draw(Canvas c, Size s, Art layer) {
    flatArt = boldArt = true;
    artLayer = layer;
    try {
      thumb(c, s);
    } finally {
      flatArt = boldArt = false;
      artLayer = Art.whole;
    }
  }

  /// Can two people play it on one phone?
  final bool twoPlayers;
}

/// A round button under the board.
class Tool {
  Tool(this.icon, this.label, this.onTap, {this.badge, this.enabled = true, this.active = false, this.toggle = false, this.color});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;
  final bool enabled, active;

  /// Neighboring toggles share one pill, like fill and cross.
  final bool toggle;
  final Color? color;
}

/// A small label + value box above the board.
class Chip2 {
  Chip2(this.label, this.value, {this.color, this.active = false});
  final String label, value;
  final Color? color;
  final bool active;
}

/// What the running game may ask of the screen that hosts it.
abstract class Host {
  LevelSpec get spec;
  Fx get fx;

  /// Rebuild header chips, hearts and tools.
  void refresh();

  /// Keep animating for [seconds] more.
  void wake(double seconds);
  void finish(bool won, {int stars, String? note});
  void draw(String note);
  int get hints;
  bool spendHint();
  void toast(String s);
  int get best;
  void submitBest(int v);
}

/// Base class of all games: one canvas, one update loop, pointer input.
abstract class MiniGame {
  late Host host;
  late Random rng;
  Size size = Size.zero;

  /// Seconds since the board appeared.
  double time = 0;
  bool over = false;
  bool started = false;

  LevelSpec get spec => host.spec;
  Fx get fx => host.fx;
  bool get twoPlayers => spec.twoPlayers;

  // ---- To be implemented by each game ----
  Color get bg;
  bool get darkBg => ThemeData.estimateBrightnessForColor(bg) == Brightness.dark;

  /// Real time games repaint all the time; others sleep when nothing moves.
  bool get realtime => false;
  void start();

  /// Called with the board size before the first paint and when it changes.
  void layout() {}
  void update(double dt) {}
  void paint(Canvas c);

  /// A game that fills the whole screen draws its world here, behind the header
  /// and the tools. Coordinates are those of the board; [screen] is the full
  /// screen in the same coordinates.
  bool get fullScreen => false;
  void paintWorld(Canvas c, Rect screen) {}
  void onDown(Offset p) {}
  void onMove(Offset p) {}
  void onUp(Offset p) {}
  /// A game with its own buttons gets every finger by itself, from the first
  /// touch until [p] is null.
  bool get multiTouch => false;
  void onFinger(int id, Offset? p) {}
  List<Tool> tools() => const [];
  List<Chip2> chips() => const [];

  /// Two sides: the chips are shown as one score board.
  bool get versus => false;

  /// Shows the score as a small tab beside the tools instead of a row above the
  /// board, so that the board gets that room.
  bool get sideScore => false;

  /// A few words next to the difficulty in the header, like the goals to reach.
  String? get headNote => null;

  /// Set by a game with its own light look: the text color of its header and
  /// tools. Such a game draws its lives on the board itself.
  Color? get softInk => null;

  /// Points of this run: shown in the light header, and the result of an endless game.
  int? get softScore => null;
  int get lives => 0;
  int get maxLives => 0;

  /// Performs one correct step. Used by the hint button and by the tests.
  bool hint() => false;

  // ---- Helpers ----
  void sfx(Sfx s, {double volume = 1}) => Sound.play(s, volume: volume);
  void buzz([int level = 0]) => Sound.buzz(level);
  void wake([double s = 1]) => host.wake(s);
  void refresh() => host.refresh();

  void win({int stars = 3, String? note}) {
    if (over) return;
    over = true;
    host.finish(true, stars: stars.clamp(1, 3), note: note);
  }

  void lose([String? note]) {
    if (over) return;
    over = true;
    host.finish(false, note: note);
  }

  Tool hintTool({String label = 'Hint'}) =>
      Tool(Icons.lightbulb_rounded, label, useHint, badge: '${host.hints}', color: Pal.sun);

  void useHint() {
    if (over || !ready) return;
    if (host.hints <= 0) {
      host.spendHint();
      return;
    }
    if (hint()) {
      host.spendHint();
      sfx(Sfx.hint);
      wake(1.5);
      refresh();
    }
  }

  /// Input is ignored until the board has flown in.
  bool get ready => time > introLength && !over;
  double get introLength => .75;

  /// Scale 0..1 for piece [i] while the board builds itself.
  double appear(num i, {double step = .012, double dur = .42}) =>
      time > 4 ? 1 : max(0, backOut((time - .08 - i * step) / dur));

  final _timers = <(double, VoidCallback)>[];

  /// Runs [f] after [s] seconds of game time.
  void after(double s, VoidCallback f) {
    _timers.add((time + s, f));
    wake(s + .8);
  }

  /// Advances the clock; called by the host.
  void tick(double dt) {
    time += dt;
    if (_timers.isNotEmpty) {
      final due = _timers.where((t) => t.$1 <= time).toList();
      _timers.removeWhere((t) => t.$1 <= time);
      for (final t in due) t.$2();
    }
    update(dt);
  }

  Offset get mid => size.center(Offset.zero);
}

/// A centred grid of square cells.
class Grid {
  Grid(this.cols, this.rows, this.cell, this.origin);

  factory Grid.fit(Size s, int cols, int rows, {double pad = 14, double top = 0, double bottom = 0, double maxCell = 92}) {
    final cell = [
      (s.width - pad * 2) / cols,
      (s.height - pad * 2 - top - bottom) / rows,
      maxCell,
    ].reduce(min);
    return Grid(cols, rows, cell,
        Offset((s.width - cell * cols) / 2, top + (s.height - top - bottom - cell * rows) / 2));
  }

  final int cols, rows;
  final double cell;
  final Offset origin;

  Rect get rect => origin & Size(cell * cols, cell * rows);
  Rect at(num c, num r) => Rect.fromLTWH(origin.dx + c * cell, origin.dy + r * cell, cell, cell);
  Rect ofIndex(int i) => at(i % cols, i ~/ cols);
  Offset center(num c, num r) => at(c, r).center;

  /// Cell under [p] as an index, or -1.
  int hit(Offset p) {
    final c = ((p.dx - origin.dx) / cell).floor(), r = ((p.dy - origin.dy) / cell).floor();
    return c < 0 || r < 0 || c >= cols || r >= rows ? -1 : r * cols + c;
  }
}
