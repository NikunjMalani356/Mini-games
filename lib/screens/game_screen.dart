import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../core/audio.dart';
import '../core/cloud.dart';
import '../core/draw.dart';
import '../core/fx.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../core/zoo.dart' show zooReload;
import '../registry.dart' show liveDef;
import 'home_screen.dart' show SettingsSheet;
import 'ui.dart';

const hintPrice = 20;

class _Tick extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _Result {
  _Result(this.won, this.stars, this.title, this.note, this.coins, {this.isDraw = false, this.score});

  /// Set for an endless run.
  final int? score;
  final bool won, isDraw;
  final int stars, coins;
  final String title;
  final String? note;
}

/// Hosts one [MiniGame]: header, board, tools, level transition and results.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.def, required this.diff, this.twoPlayers = false, this.startLevel, this.onGame});
  final GameDef def;
  final Difficulty diff;
  final bool twoPlayers;
  final int? startLevel;

  /// Lets tests get hold of the running game.
  final void Function(MiniGame g)? onGame;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin, WidgetsBindingObserver implements Host {
  late final Ticker _ticker = createTicker(_onTick);
  late final AnimationController _wipe = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  final _frame = _Tick();
  final _boardKey = GlobalKey();

  @override
  final Fx fx = Fx();
  @override
  late LevelSpec spec;
  late MiniGame game;
  late int _level;

  /// Best score before this run began.
  int _oldBest = 0;
  int _fails = 0, _hints = 3, _pointer = -1;
  int _run = 0;
  double _awake = 0;
  Duration _last = Duration.zero;
  _Result? _result;
  String? _toast;
  bool _swapped = true, _paused = false, _busy = false, _doubled = false;
  DateTime _began = DateTime.now();

  GameDef get def => liveDef(widget.def);
  Color get _onBg => game.darkBg ? Colors.white : Pal.slate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Sound.enterGame();
    _level = widget.startLevel ?? (widget.twoPlayers || def.endless ? 1 : Store.level(def.id, widget.diff));
    if (def.endless) _level = 1;
    if (!widget.twoPlayers) {
      Store.lastGame = def.id;
      Store.lastDiff = widget.diff;
    }
    _wipe.addListener(_onWipe);
    _load();
    _wipe.value = .3;
    _announce(quiet: true);
    _swapped = false;
    _wipe.forward();
  }

  /// Hot reload while developing: the running game was set up by the old code,
  /// so the level starts again with the new one.
  @override
  void reassemble() {
    super.reassemble();
    clearTextCache();
    zooReload();
    _load();
    game.started = _swapped;
    wake(3);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Sound.leaveGame();
    game.close();
    _ticker.dispose();
    _wipe.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _paused = state != AppLifecycleState.resumed;
    if (!_paused) _last = Duration.zero;
  }

  // ---- Level flow ----

  void _load() {
    spec = LevelSpec(def.id, widget.diff, _level,
        ease: min(.2, (_fails ~/ 2) * .06), attempt: _fails ~/ 2, twoPlayers: widget.twoPlayers);
    game = def.create()
      ..host = this
      ..rng = def.endless ? Random() : Random(spec.seed);
    _oldBest = best;
    _hints = 3;
    _result = null;
    _doubled = false;
    _began = DateTime.now();
    _run++;
    _pointer = -1;
    fx.clear();
    game.start();
    widget.onGame?.call(game);
    Cloud.log.levelStart(_level, mode: def.id, difficulty: widget.diff.name);
  }

  void _logEnd({required bool won, int stars = 0}) {
    Cloud.roundFinished();
    final seconds = DateTime.now().difference(_began).inSeconds;
    if (won) {
      Cloud.log.levelComplete(_level, mode: def.id, difficulty: widget.diff.name, stars: stars, moves: 0, seconds: seconds);
    } else {
      Cloud.log.levelFail(_level, mode: def.id, difficulty: widget.diff.name, seconds: seconds);
    }
  }

  /// Names the next level with a sound. Coming from the mode list it is [quiet]:
  /// only a hard level makes itself heard.
  void _announce({bool quiet = false}) {
    final hard = !widget.twoPlayers && (spec.kind == LevelKind.hard || spec.kind == LevelKind.superHard);
    if (hard || !quiet) Sound.play(hard ? Sfx.hard : Sfx.whoosh);
  }

  void _onWipe() {
    if (!_swapped && _wipe.value >= .72) {
      _swapped = true;
      game.started = true;
      Sound.play(Sfx.start, volume: .8);
      wake(2.2);
    }
    _frame.ping();
  }

  /// Covers the screen, swaps the level underneath and uncovers it.
  Future<void> _go(int level) async {
    if (_wipe.isAnimating) return;
    _level = level;
    final next = LevelSpec(def.id, widget.diff, level, twoPlayers: widget.twoPlayers);
    _swapped = true; // The old game stays put until it is covered.
    spec = next;
    _announce();
    await _wipe.animateTo(.3, duration: const Duration(milliseconds: 420)).orCancel.catchError((_) {});
    if (!mounted) return;
    setState(_load);
    _swapped = false;
    _wipe.forward();
  }

  /// The big button of the result: the next round, after an ad if one is due.
  /// Trying a lost level again never shows one.
  Future<void> _onward(bool good) async {
    if (_busy) return;
    if (good || def.endless) {
      _busy = true;
      await Cloud.betweenRounds();
      _busy = false;
      if (!mounted) return;
    }
    good ? _next() : _restart();
  }

  void _next() {
    _fails = 0;
    _wipe.value = 0;
    _go(_level + 1);
  }

  void _restart() {
    if (_wipe.isAnimating) return;
    if (!game.over) _fails++; // Starting over counts as a try as well.
    _wipe.value = 0;
    _go(_level);
  }

  /// An endless run is over: the score is the result.
  void _finishEndless(String? note) {
    final run = _run, score = game.softScore ?? 0, record = score > _oldBest;
    _logEnd(won: false);
    wake(4);
    submitBest(score);
    fx.shake(12);
    Sound.play(Sfx.lose);
    Sound.buzz(2);
    final coins = min(500, score ~/ def.pointsPerCoin);
    Store.coins += coins;
    refresh();
    Future.delayed(const Duration(milliseconds: 1000), () {
      if (!mounted || run != _run) return;
      if (record) {
        fx.confetti(MediaQuery.sizeOf(context));
        Sound.play(Sfx.win);
        wake(4);
      }
      setState(() => _result = _Result(false, 0, record ? 'New best!' : 'Game over', note, coins, score: score));
    });
  }

  @override
  void finish(bool won, {int stars = 3, String? note}) {
    if (def.endless) return _finishEndless(note);
    final run = _run;
    _logEnd(won: won, stars: stars);
    wake(4);
    if (won) {
      fx.confetti(MediaQuery.sizeOf(context));
      Sound.play(Sfx.win);
      Sound.buzz(2);
    } else {
      _fails++;
      Sound.play(Sfx.lose);
      Sound.buzz(2);
      fx.shake(12);
    }
    var coins = 0;
    if (won && !widget.twoPlayers) {
      coins =
          5 + stars * 3 + widget.diff.index * 4 + switch (spec.kind) { LevelKind.hard => 8, LevelKind.superHard => 15, _ => 0 };
      Store.coins += coins;
      if (_level >= Store.level(def.id, widget.diff)) Store.setLevel(def.id, widget.diff, _level + 1);
    }
    refresh();
    Future.delayed(Duration(milliseconds: won ? 1250 : 1000), () {
      if (!mounted || run != _run) return;
      final title = widget.twoPlayers
          ? (note ?? 'Round over')
          : won
              ? const ['Nice one!', 'Great job!', 'Brilliant!'][stars - 1]
              : 'So close!';
      setState(() => _result = _Result(won, stars, title, widget.twoPlayers ? null : note, coins));
      if (won && !widget.twoPlayers) {
        for (var i = 0; i < stars; i++) {
          Future.delayed(
              Duration(milliseconds: 350 + i * 230), () => mounted ? Sound.play(i == 0 ? Sfx.star : Sfx.merge(5 + i * 2)) : null);
        }
        Future.delayed(const Duration(milliseconds: 1150), () => mounted ? Sound.play(Sfx.coin) : null);
      }
    });
  }

  @override
  void draw(String note) {
    if (game.over) return;
    game.over = true;
    final run = _run;
    _logEnd(won: false);
    Sound.play(Sfx.undo);
    refresh();
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted && run == _run) setState(() => _result = _Result(false, 0, "It's a draw", note, 0, isDraw: true));
    });
  }

  // ---- Host services ----

  @override
  int get hints => _hints;
  @override
  int get best => Store.best(def.id, widget.diff);
  @override
  void submitBest(int v) {
    if (!widget.twoPlayers) Store.submitBest(def.id, widget.diff, v);
  }

  @override
  bool spendHint() {
    if (_hints > 0) {
      setState(() => _hints--);
      return true;
    }
    if (Cloud.hasVideo) {
      _moreHints();
      return false;
    }
    if (Store.coins >= hintPrice) {
      Store.coins -= hintPrice;
      setState(() => _hints++);
      Sound.play(Sfx.coin);
      toast('+1 hint for $hintPrice coins');
      return true;
    }
    toast('You need $hintPrice coins for a hint');
    Sound.play(Sfx.wrong);
    return false;
  }

  /// Out of hints: a video or coins.
  Future<void> _moreHints() async {
    if (_busy) return;
    _busy = _paused = true;
    final rich = Store.coins >= hintPrice;
    final pick = await popSheet<String>(
        context,
        (c) => Sheet(children: [
              const Icon(Icons.lightbulb_rounded, size: 54, color: Pal.sun),
              const SizedBox(height: 8),
              const Label('Need a hint?', size: 24, heavy: true),
              const SizedBox(height: 18),
              _wide(Pal.go, Icons.play_circle_fill_rounded, 'WATCH A VIDEO', () => Navigator.of(c).pop('video')),
              const SizedBox(height: 10),
              _wide(rich ? Pal.plum : const Color(0xFFB9BEC8), null, 'USE $hintPrice COINS', rich ? () => Navigator.of(c).pop('coins') : null),
              const SizedBox(height: 6),
              TextButton(onPressed: () => Navigator.of(c).pop(), child: Label('Not now', size: 15, color: alpha(Pal.slate, .6))),
            ]));
    final video = pick == 'video';
    final got = video ? await Cloud.watch('hint') : pick == 'coins';
    if (!mounted) return;
    _busy = _paused = false;
    _last = Duration.zero;
    wake(1);
    if (!got) return video ? toast('No reward this time') : null;
    if (!video) Store.coins -= hintPrice;
    Cloud.log.boosterUsed('hint', level: _level, paidWith: video ? 'ad' : 'coins');
    Sound.play(Sfx.coin);
    setState(() => _hints++);
    toast('+1 hint');
  }

  Widget _wide(Color color, IconData? icon, String s, VoidCallback? f) => SizedBox(
        width: double.infinity,
        child: PressButton(
          color: color,
          onTap: f,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, color: Colors.white, size: 24), const SizedBox(width: 8)],
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Label(s, size: 17, heavy: true, color: Colors.white))),
          ]),
        ),
      );

  /// A video doubles the coins of the round once.
  Future<void> _double(_Result r) async {
    if (_busy || _doubled) return;
    _busy = true;
    final got = await Cloud.watch('double_coins');
    _busy = false;
    if (!mounted || !got) return;
    Store.coins += r.coins;
    Sound.play(Sfx.coin);
    setState(() => _doubled = true);
  }

  @override
  void toast(String s) {
    if (!mounted) return;
    setState(() => _toast = s);
    Future.delayed(const Duration(milliseconds: 1700), () {
      if (mounted && _toast == s) setState(() => _toast = null);
    });
  }

  @override
  void refresh() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() {}) : null);
    } else {
      setState(() {});
    }
  }

  @override
  void wake(double seconds) {
    _awake = max(_awake, seconds);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration now) {
    final dt = _last == Duration.zero ? 1 / 60 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (_paused || !game.started) return;
    final d = min(dt, 1 / 20);
    game.tick(d);
    fx.update(d);
    _awake -= d;
    _frame.ping();
    if (_awake <= 0 && !fx.busy && !(game.realtime && !game.over)) _ticker.stop();
  }

  /// Settings with the actions of this game, behind the gear of the light header.
  void _settings() {
    _paused = true;
    Widget action(BuildContext c, String s, Color color, VoidCallback f) => Expanded(
          child: PressButton(
              color: color,
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
              onTap: () {
                Navigator.of(c).pop();
                f();
              },
              child: FittedBox(fit: BoxFit.scaleDown, child: Label(s, size: 14.5, color: Colors.white))),
        );
    popSheet(
        context,
        (c) => SettingsSheet(extra: [
              const SizedBox(height: 14),
              Row(children: [
                action(c, 'Restart', Pal.blue, _restart),
              ]),
            ])).then((_) {
      if (!mounted) return;
      _last = Duration.zero;
      _paused = false;
      wake(1);
    });
  }

  // ---- Input ----

  void _down(PointerDownEvent e) {
    if (game.multiTouch) return _paused ? null : game.onFinger(e.pointer, e.localPosition);
    if (_pointer != -1 || !game.ready || _paused) return;
    _pointer = e.pointer;
    wake(1);
    game.onDown(e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    if (game.multiTouch) return game.onFinger(e.pointer, e.localPosition);
    if (e.pointer != _pointer) return;
    wake(1);
    if (!game.over) game.onMove(e.localPosition);
  }

  void _up(PointerEvent e) {
    if (game.multiTouch) return game.onFinger(e.pointer, null);
    if (e.pointer != _pointer) return;
    _pointer = -1;
    wake(1);
    if (!game.over) game.onUp(e.localPosition);
  }

  // ---- UI ----

  void _paintBoard(Canvas c, Size s) {
    if (game.size != s) {
      game.size = s;
      game.layout();
    }
    if (!game.started) return;
    final o = fx.shakeOffset;
    c.save();
    c.translate(o.dx, o.dy);
    game.paint(c);
    c.restore();
  }

  void _paintWorld(Canvas c, Size s) {
    if (!game.started || game.size.isEmpty) return;
    final o = _boardOffset, k = fx.shakeOffset;
    c.save();
    c.translate(o.dx + k.dx, o.dy + k.dy);
    game.paintWorld(c, (-o & s).inflate(16));
    c.restore();
  }

  Offset get _boardOffset {
    final b = _boardKey.currentContext?.findRenderObject() as RenderBox?;
    final root = context.findRenderObject() as RenderBox?;
    if (b == null || root == null || !b.hasSize) return Offset.zero;
    return b.localToGlobal(Offset.zero, ancestor: root);
  }

  @override
  Widget build(BuildContext context) {
    final chips = game.chips();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The ready-made styles paint the navigation bar black, so clear it.
      value: (game.darkBg ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: game.darkBg ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Material(
        child: Stack(children: [
          // Some games change their background with the turn.
          Positioned.fill(child: AnimatedContainer(duration: const Duration(milliseconds: 380), color: game.bg)),
          if (game.fullScreen)
            Positioned.fill(
              child: RepaintBoundary(child: CustomPaint(painter: PaintFn(_paintWorld, repaint: _frame, live: true))),
            ),
          SafeArea(
            child: Column(children: [
              _header(),
              if (chips.isNotEmpty && !game.sideScore) _chipRow(chips),
              if (game.maxLives > 0 && game.softInk == null) _hearts(),
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: RepaintBoundary(
                    child: CustomPaint(
                        key: _boardKey, size: Size.infinite, painter: PaintFn(_paintBoard, repaint: _frame, live: true)),
                  ),
                ),
              ),
              if (game.sideScore)
                Stack(alignment: Alignment.center, children: [
                  SizedBox(width: double.infinity, child: Center(heightFactor: 1, child: _tools())),
                  Positioned(left: 0, child: _scoreTab(chips.first, chips.last)),
                ])
              else
                _tools(),
              // Full screen games keep the whole screen.
              if (!game.fullScreen) AdBar(color: game.bg),
            ]),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: PaintFn((c, s) {
                    if (game.fullScreen && game.started && !game.size.isEmpty && _result == null) {
                      final b = _boardOffset;
                      c.save();
                      c.translate(b.dx, b.dy);
                      game.paintOver(c, -b & s);
                      c.restore();
                    }
                    if (!fx.busy) return;
                    final o = game.over && _result != null ? Offset.zero : _boardOffset;
                    c.translate(o.dx, o.dy);
                    fx.paint(c);
                  }, repaint: _frame, live: true),
                ),
              ),
            ),
          ),
          if (_toast != null) _toastBox(),
          if (_result != null) _resultPanel(_result!),
          Positioned.fill(
            child: ListenableBuilder(
              listenable: _wipe,
              builder: (_, __) => IgnorePointer(
                ignoring: _wipe.value == 0 || _wipe.value > .85,
                child: _wipe.value == 0 || _wipe.value == 1
                    ? const SizedBox.shrink()
                    : CustomPaint(size: Size.infinite, painter: PaintFn(_paintWipe, live: true)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  /// The light header: back, level, score, settings.
  Widget _softHeader(Color ink) {
    Widget part(String s, String v, [IconData? icon]) => Expanded(
          child: Column(children: [
            Label(s, size: 16.5, color: ink, bold: false),
            const SizedBox(height: 1),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(children: [
                if (icon != null) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(icon, size: 19, color: ink)),
                Label(v, size: 21, heavy: true, color: ink),
              ]),
            ),
          ]),
        );
    final k = spec.kind;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Row(children: [
        _lift(RoundIcon(Icons.arrow_back_rounded, () => Navigator.of(context).pop(), size: 46, iconColor: ink, tip: 'Back')),
        const SizedBox(width: 18),
        part('Level', '$_level', k == LevelKind.normal ? null : (k == LevelKind.relax ? Icons.spa_rounded : Icons.local_fire_department_rounded)),
        part('Score', '${game.softScore ?? 0}'),
        const SizedBox(width: 18),
        _lift(RoundIcon(Icons.settings_rounded, _settings, size: 46, iconColor: ink, tip: 'Settings')),
      ]),
    );
  }

  /// The faint warm glow under the white buttons of the light look.
  Widget _lift(Widget w) => DecoratedBox(
      decoration: const BoxDecoration(
          shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x33E3A987), blurRadius: 8, offset: Offset(0, 3))]),
      child: w);

  Widget _header() {
    if (game.softInk case final ink?) return _softHeader(ink);
    final k = spec.kind;
    final note = game.headNote;
    final boxed = game.fullScreen && !game.darkBg, on = boxed ? Colors.white : _onBg;
    final tag = '${widget.twoPlayers ? '2 PLAYERS' : spec.diff.label.toUpperCase()}${note == null ? '' : '  •  ${note.toUpperCase()}'}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(children: [
        RoundIcon(Icons.chevron_left_rounded, () => Navigator.of(context).pop(), size: 48, tip: 'Back'),
        Expanded(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
              decoration: BoxDecoration(color: _box, borderRadius: BorderRadius.circular(20)),
              child: Label(tag, size: 10.5, heavy: true, color: Colors.white, maxLines: 1),
            ),
            const SizedBox(height: 4),
            // Over a light world that moves below, the words need their own box.
            Container(
              padding: boxed ? const EdgeInsets.symmetric(horizontal: 12, vertical: 1) : null,
              decoration: boxed ? BoxDecoration(color: _box, borderRadius: BorderRadius.circular(12)) : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(children: [
                  if (!widget.twoPlayers && k != LevelKind.normal)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: Icon(k == LevelKind.relax ? Icons.spa_rounded : Icons.local_fire_department_rounded, size: 20, color: on),
                    ),
                  if (def.endless)
                    Padding(
                        padding: const EdgeInsets.only(right: 5), child: Icon(Icons.emoji_events_rounded, size: 21, color: on)),
                  Label(def.endless ? 'Best $best' : (widget.twoPlayers ? 'Round $_level' : 'Level $_level'), size: 20, color: on),
                ]),
              ),
            ),
          ]),
        ),
        RoundIcon(Icons.replay_rounded, _restart, size: 48, tip: 'Restart'),
      ]),
    );
  }

  /// Dark box behind scores; a deeper tone of the game's own color.
  Color get _box => game.fullScreen ? const Color(0x80000000) : Color.lerp(game.bg, const Color(0xFF1B2028), game.darkBg ? .6 : .68)!;

  /// The score as half a disc on the edge of the screen. It is turned so that
  /// each number stands on the side of its own goal.
  Widget _scoreTab(Chip2 a, Chip2 b) => Container(
        width: 43,
        height: 86,
        padding: const EdgeInsets.only(right: 7),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.horizontal(right: Radius.circular(43))),
        child: RotatedBox(
          quarterTurns: 3,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Label(a.value, size: 23, heavy: true, color: a.color!),
            Container(
                width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: 6), decoration: const BoxDecoration(color: Pal.slate, shape: BoxShape.circle)),
            Label(b.value, size: 23, heavy: true, color: b.color!),
          ]),
        ),
      );

  Widget _chipRow(List<Chip2> chips) {
    Widget one(Chip2 h, {bool side = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Label(h.label.toUpperCase(), size: 11, heavy: true, color: side ? shade(h.color!, .12) : Colors.white)),
          const SizedBox(height: 1),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Label(h.value, size: 18, heavy: true, color: side ? shade(h.color!, .12) : (h.color == null ? Colors.white : Pal.aqua))),
        ]);
    if (game.versus) {
      final a = chips.first, b = chips.last;
      Widget side(Chip2 h) => Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
              decoration: BoxDecoration(color: h.active ? alpha(Colors.white, .16) : Colors.transparent, borderRadius: BorderRadius.circular(12)),
              child: one(h, side: true),
            ),
          );
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(maxWidth: 330),
        decoration: BoxDecoration(color: _box, borderRadius: BorderRadius.circular(15)),
        child: Row(children: [
          side(a),
          SizedBox(
              width: 96,
              child: chips.length > 2 ? one(chips[1]) : const Label('VS', size: 18, heavy: true, color: Colors.white)),
          side(b),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final h in chips)
          Flexible(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 5),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              constraints: const BoxConstraints(minWidth: 96),
              decoration: BoxDecoration(color: _box, borderRadius: BorderRadius.circular(12)),
              child: one(h),
            ),
          ),
      ]),
    );
  }

  Widget _hearts() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < game.maxLives; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 260),
                scale: i < game.lives ? 1 : .75,
                child: Icon(Icons.favorite_rounded, size: 27, color: i < game.lives ? const Color(0xFFB92B26) : alpha(_onBg, .2)),
              ),
            ),
        ]),
      );

  Widget _badge(String s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        constraints: const BoxConstraints(minWidth: 23),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFB9BEC8), width: 1.5)),
        child: Label(s, size: 11.5, heavy: true, color: Pal.slate),
      );

  Widget _tools() {
    final list = game.tools();
    if (list.isEmpty) return const SizedBox(height: 14);
    final toggles = [for (final t in list) if (t.toggle) t];
    var i = 4;
    Widget drop(String k, Widget w) => DropIn(key: ValueKey('$_run-$k'), index: i++, child: w);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        for (final (n, t) in list.indexed)
          if (!t.toggle) drop('$n', game.softInk == null ? _tool(t) : _softTool(t, game.softInk!)) else if (t == toggles.first) drop('$n', _togglePill(toggles)),
      ]),
    );
  }

  Widget _softTool(Tool t, Color ink) => Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(clipBehavior: Clip.none, children: [
          _lift(RoundIcon(t.icon, t.enabled ? t.onTap : null,
              size: 64, tip: t.label, iconColor: t.enabled ? (t.color ?? ink) : alpha(ink, .22))),
          if (t.badge != null)
            Positioned(
              right: -7,
              top: -5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFE93B3B), borderRadius: BorderRadius.circular(12)),
                child: Label(t.badge!, size: 14, color: Colors.white),
              ),
            ),
        ]),
        const SizedBox(height: 5),
        Label(t.label, size: 12, color: alpha(ink, t.enabled ? 1 : .45)),
      ]);

  Widget _tool(Tool t) => Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(clipBehavior: Clip.none, children: [
          RoundIcon(t.icon, t.enabled ? t.onTap : null,
              size: 56,
              tip: t.label,
              color: !t.enabled ? Pal.night : (t.active ? Colors.white : (t.color == null ? Pal.plum : Pal.amber)),
              iconColor: !t.enabled ? const Color(0xFF69727F) : (t.active ? Pal.plum : Colors.white)),
          if (t.badge != null) Positioned(right: -6, top: -4, child: _badge(t.badge!)),
        ]),
        const SizedBox(height: 4),
        SizedBox(
            width: 92,
            child: Center(
              child: Container(
                padding: game.fullScreen ? const EdgeInsets.symmetric(horizontal: 9, vertical: 2) : EdgeInsets.zero,
                decoration: game.fullScreen ? BoxDecoration(color: _box, borderRadius: BorderRadius.circular(10)) : null,
                child: FittedBox(fit: BoxFit.scaleDown, child: Label(t.label, size: 12, color: game.fullScreen ? Colors.white : _onBg)),
              ),
            )),
      ]);

  /// Two or more modes in one pill; the active one sits in a white circle.
  Widget _togglePill(List<Tool> list) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          height: 56,
          decoration: BoxDecoration(color: Pal.ice, borderRadius: BorderRadius.circular(28)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final t in list)
              Semantics(
                button: true,
                selected: t.active,
                label: t.label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Sound.play(Sfx.select);
                    Sound.buzz();
                    t.onTap();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 58,
                    height: 56,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: t.active ? Colors.white : Pal.ice,
                        border: Border.all(color: t.active ? const Color(0xFF7FB2CB) : Pal.ice, width: 3)),
                    child: Icon(t.icon, size: 28, color: t.active ? Pal.slate : const Color(0xFF7DB0C8)),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Label(list.where((t) => t.active).firstOrNull?.label ?? '', size: 12, color: _onBg),
      ]);

  Widget _toastBox() => Align(
        alignment: const Alignment(0, .62),
        child: IgnorePointer(
          child: DropIn(
            index: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: Pal.slate, borderRadius: BorderRadius.circular(20)),
              child: Label(_toast!, color: Colors.white),
            ),
          ),
        ),
      );

  Widget _resultPanel(_Result r) {
    final good = r.won || widget.twoPlayers;
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        key: ValueKey('res$_run'),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1500),
        builder: (_, t, __) => ColoredBox(
          color: alpha(Pal.slate, .62 * easeOut(t * 4)),
          child: Transform.translate(
            offset: Offset(0, 320 * (1 - backOut(t * 3))),
            child: Opacity(
              opacity: clamp01(t * 6),
              child: Sheet(children: [
                if (good && !widget.twoPlayers)
                  SizedBox(
                    height: 92,
                    child: CustomPaint(
                      size: const Size(240, 92),
                      painter: PaintFn((c, s) {
                        for (var i = 0; i < 3; i++) {
                          final p = Offset(s.width / 2 + (i - 1) * 74, i == 1 ? 40 : 54);
                          final rad = i == 1 ? 40.0 : 32.0;
                          c.drawPath(starPath(p, rad), fill(const Color(0xFFE3E6F3)));
                          final k = i < r.stars ? backOut((t - .22 - i * .15) / .2) : 0.0;
                          if (k > 0) {
                            c.drawPath(starPath(p, rad * k), fill(Pal.sun));
                          }
                        }
                      }, live: true),
                    ),
                  ),
                Label(r.title, size: 27, heavy: true),
                if (r.score != null) ...[
                  FittedBox(fit: BoxFit.scaleDown, child: Label('${(r.score! * easeOut((t - .15) / .5)).round()}', size: 64, heavy: true, color: Pal.plum)),
                  if (r.score! <= _oldBest) Label('Best $_oldBest', size: 17, color: Pal.slate),
                  const SizedBox(height: 4),
                ],
                const SizedBox(height: 4),
                Label(
                    r.note ??
                        (widget.twoPlayers
                            ? 'Good game!'
                            : r.won
                                ? '${spec.diff.label} level $_level cleared'
                                : 'Take a breath and try again'),
                    size: 16,
                    bold: false,
                    color: alpha(Pal.slate, .7)),
                if (r.coins > 0) ...[
                  const SizedBox(height: 14),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const CoinIcon(size: 26),
                    const SizedBox(width: 7),
                    Label('+${(r.coins * (_doubled ? 2 : 1) * easeOut((t - .55) / .4)).round()}', size: 22, color: const Color(0xFFC77F08)),
                    ListenableBuilder(
                      listenable: Cloud.videoChanged,
                      builder: (_, __) => _doubled || !Cloud.hasVideo
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(left: 14),
                              child: PressButton(
                                color: Pal.amber,
                                radius: 14,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                onTap: t < .6 ? null : () => _double(r),
                                child: const Row(children: [
                                  Icon(Icons.play_circle_fill_rounded, size: 20, color: Colors.white),
                                  SizedBox(width: 5),
                                  Label('x2', size: 16, heavy: true, color: Colors.white),
                                ]),
                              ),
                            ),
                    ),
                  ]),
                ],
                if (r.won && !widget.twoPlayers) ...[const SizedBox(height: 14), WaveStrip(from: _level + 1, color: Pal.plum)],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: PressButton(
                    color: good ? Pal.go : Pal.plum,
                    onTap: t < .3 ? null : () => _onward(good),
                    child: Label(
                        widget.twoPlayers
                            ? 'NEXT ROUND'
                            : r.won
                                ? 'NEXT LEVEL'
                                : (def.endless ? 'PLAY AGAIN' : 'TRY AGAIN'),
                        size: 18,
                        heavy: true,
                        color: Colors.white),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Label('Back to menu', size: 15, color: alpha(Pal.slate, .6))),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Light cards get a stronger tone, so the white level name stays readable.
  Color get _wipeColor => ThemeData.estimateBrightnessForColor(def.card) == Brightness.dark ? def.card : def.ink == Colors.white ? shade(def.card, -.3) : def.ink;

  /// Circle that closes over the old level, names the next one and opens again.
  void _paintWipe(Canvas c, Size s) {
    final v = _wipe.value;
    final m = s.center(Offset.zero);
    final full = m.distance + 20;
    final kind = widget.twoPlayers ? LevelKind.normal : spec.kind;
    final color = switch (kind) {
      LevelKind.hard => const Color(0xFFD93A4F),
      LevelKind.superHard => const Color(0xFF7A1FA2),
      LevelKind.relax => const Color(0xFF17A589),
      _ => _wipeColor,
    };
    final out = easeInOut((v - .74) / .26);
    if (v < .3) {
      c.drawCircle(m, full * easeInOut(v / .3), fill(color));
    } else {
      c.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(Offset.zero & s)
            ..addOval(Rect.fromCircle(center: m, radius: full * out)),
          fill(color));
    }
    final a = clamp01((v - .22) / .1) * (1 - clamp01((v - .72) / .08));
    if (a <= 0) return;
    final pop = backOut((v - .24) / .16);
    final spin = v * 2.2;
    c.save();
    c.translate(m.dx, m.dy - 74);
    c.rotate(spin * .3);
    for (var i = 0; i < 12; i++) {
      c.rotate(pi / 6);
      c.drawPath(polygon([const Offset(-9, -60), const Offset(9, -60), Offset(26, -full), Offset(-26, -full)]),
          fill(alpha(Colors.white, .055 * a)));
    }
    c.restore();
    at(c, m - const Offset(0, 74), pop, () {
      final p = fill(alpha(Colors.white, a));
      switch (kind) {
        case LevelKind.hard || LevelKind.superHard:
          _flame(c, 40, p, color);
        case LevelKind.relax:
          _leaf(c, 38, p);
        default:
          c.drawPath(starPath(Offset.zero, 40), p);
      }
    });
    text(c, def.endless ? spec.diff.label : (widget.twoPlayers ? 'Round $_level' : 'Level $_level'), m, 46, alpha(Colors.white, a), scale: .7 + .3 * pop);
    text(
        c,
        widget.twoPlayers
            ? def.title
            : switch (kind) {
                LevelKind.hard => 'HARD LEVEL',
                LevelKind.superHard => 'SUPER HARD!',
                LevelKind.relax => 'Relax level, take it easy',
                _ => def.title,
              },
        m + const Offset(0, 40),
        19,
        alpha(Colors.white, a * .92));
  }

  void _flame(Canvas c, double r, Paint p, Color inner) {
    Path f(double k) => Path()
      ..moveTo(0, -r * k)
      ..cubicTo(r * .2 * k, -r * .3 * k, r * .9 * k, -r * .1 * k, r * .75 * k, r * .5)
      ..cubicTo(r * .6 * k, r * 1.05, -r * .6 * k, r * 1.05, -r * .75 * k, r * .5)
      ..cubicTo(-r * .85 * k, r * .1, -r * .35 * k, -r * .1 * k, 0, -r * k)
      ..close();
    c.drawPath(f(1), p);
    c.drawPath(f(.5).shift(Offset(0, r * .1)), fill(alpha(inner, p.color.a)));
  }

  void _leaf(Canvas c, double r, Paint p) {
    for (final k in [-1.0, 0.0, 1.0]) {
      c.save();
      c.translate(0, r * .7);
      c.rotate(k * .85);
      c.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(-r * .55, -r * .8, 0, -r * 1.5)
            ..quadraticBezierTo(r * .55, -r * .8, 0, 0),
          p);
      c.restore();
    }
  }
}

/// Small preview of what kind of levels come next.
class WaveStrip extends StatelessWidget {
  const WaveStrip({super.key, required this.from, required this.color, this.count = 6});
  final int from, count;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        width: count * 44,
        child: CustomPaint(
          painter: PaintFn((c, s) {
            Offset pos(int i) {
              final k = LevelSpec.kindOf(from + i);
              final h = switch (k) { LevelKind.superHard => .25, LevelKind.hard => .32, LevelKind.relax => .72, _ => .55 };
              return Offset((i + .5) * s.width / count, s.height * h);
            }

            for (var i = 0; i < count - 1; i++) c.drawLine(pos(i), pos(i + 1), stroke(const Color(0xFFD9DDEE), 4));
            for (var i = 0; i < count; i++) {
              final k = LevelSpec.kindOf(from + i);
              final col = switch (k) {
                LevelKind.hard => Pal.red,
                LevelKind.superHard => const Color(0xFF7A1FA2),
                LevelKind.relax => Pal.mint,
                _ => color,
              };
              c.drawCircle(pos(i), i == 0 ? 14 : 11, fill(i == 0 ? col : shade(col, .25)));
              text(c, '${from + i}', pos(i), i == 0 ? 13 : 10.5, Colors.white);
            }
          }),
        ),
      );
}
