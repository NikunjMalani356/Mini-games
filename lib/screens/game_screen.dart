import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/fx.dart';
import '../core/game.dart';
import '../core/level.dart';
import '../core/store.dart';
import 'ui.dart';

const hintPrice = 20;

class _Tick extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _Result {
  _Result(this.won, this.stars, this.title, this.note, this.coins, {this.isDraw = false});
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
  int _fails = 0, _hints = 3, _pointer = -1;
  int _run = 0;
  double _awake = 0;
  Duration _last = Duration.zero;
  _Result? _result;
  String? _toast;
  bool _swapped = true, _paused = false;

  GameDef get def => widget.def;
  Color get _onBg => game.darkBg ? Colors.white : Pal.ink;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _level = widget.startLevel ?? (widget.twoPlayers ? 1 : Store.level(def.id, widget.diff));
    if (!widget.twoPlayers) {
      Store.lastGame = def.id;
      Store.lastDiff = widget.diff;
    }
    _wipe.addListener(_onWipe);
    _load();
    _wipe.value = .3;
    _announce();
    _swapped = false;
    _wipe.forward();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      ..rng = Random(spec.seed);
    _hints = 3;
    _result = null;
    _run++;
    _pointer = -1;
    fx.clear();
    game.start();
    widget.onGame?.call(game);
  }

  void _announce() {
    final hard = !widget.twoPlayers && (spec.kind == LevelKind.hard || spec.kind == LevelKind.superHard);
    Sound.play(hard ? Sfx.hard : Sfx.whoosh);
  }

  void _onWipe() {
    if (!_swapped && _wipe.value >= .72) {
      _swapped = true;
      game.started = true;
      Sound.play(Sfx.start, volume: .8);
      wake(2.2);
      if (!Store.seen(def.id)) {
        Store.markSeen(def.id);
        WidgetsBinding.instance.addPostFrameCallback((_) => _help());
      }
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

  @override
  void finish(bool won, {int stars = 3, String? note}) {
    final run = _run;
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

  void _help() {
    if (!mounted) return;
    _paused = true;
    popSheet(context, (c) => HelpSheet(def: def)).then((_) {
      _paused = false;
      _last = Duration.zero;
      if (mounted) wake(1.5);
    });
  }

  // ---- Input ----

  void _down(PointerDownEvent e) {
    if (_pointer != -1 || !game.ready || _paused) return;
    _pointer = e.pointer;
    wake(1);
    game.onDown(e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    wake(1);
    if (!game.over) game.onMove(e.localPosition);
  }

  void _up(PointerEvent e) {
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
      value: game.darkBg ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        child: Stack(children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [shade(game.bg, game.darkBg ? .07 : .35), game.bg]),
              ),
            ),
          ),
          SafeArea(
            child: Column(children: [
              _header(),
              if (chips.isNotEmpty) _chipRow(chips),
              if (game.maxLives > 0) _hearts(),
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
              _tools(),
            ]),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: PaintFn((c, s) {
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

  Widget _header() {
    final k = spec.kind;
    final tag = widget.twoPlayers ? '2 PLAYERS' : spec.diff.label.toUpperCase();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: Row(children: [
        RoundIcon(Icons.arrow_back_rounded, () => Navigator.of(context).pop(), tip: 'Back'),
        const SizedBox(width: 46 + 8),
        Expanded(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: alpha(_onBg, .16), borderRadius: BorderRadius.circular(20)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Label(tag, size: 11, color: _onBg)),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(children: [
                if (!widget.twoPlayers && k != LevelKind.normal)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(k == LevelKind.relax ? Icons.spa_rounded : Icons.local_fire_department_rounded,
                        size: 18, color: k == LevelKind.relax ? Pal.mint : Pal.coral),
                  ),
                Label(widget.twoPlayers ? 'Round $_level' : 'Level $_level', size: 21, color: _onBg),
              ]),
            ),
          ]),
        ),
        RoundIcon(Icons.question_mark_rounded, _help, tip: 'How to play'),
        const SizedBox(width: 8),
        RoundIcon(Icons.refresh_rounded, _restart, tip: 'Restart'),
      ]),
    );
  }

  Widget _chipRow(List<Chip2> chips) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final h in chips)
            Flexible(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                constraints: const BoxConstraints(minWidth: 82),
                decoration: BoxDecoration(
                  color: h.active ? (h.color ?? Pal.primary) : alpha(_onBg, .13),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(children: [
                  Label(h.label.toUpperCase(), size: 10.5, maxLines: 1, color: h.active ? Colors.white : alpha(_onBg, .75)),
                  FittedBox(
                    child: Label(h.value,
                        size: 18,
                        color:
                            h.active ? Colors.white : (h.color != null && game.darkBg ? shade(h.color!, .3) : h.color ?? _onBg)),
                  ),
                ]),
              ),
            ),
        ]),
      );

  Widget _hearts() => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < game.maxLives; i++)
            AnimatedScale(
              duration: const Duration(milliseconds: 260),
              scale: i < game.lives ? 1 : .8,
              child: Icon(i < game.lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: 25, color: i < game.lives ? Pal.red : alpha(_onBg, .3)),
            ),
        ]),
      );

  Widget _tools() {
    final list = game.tools();
    if (list.isEmpty) return const SizedBox(height: 14);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        for (final (i, t) in list.indexed)
          DropIn(
            key: ValueKey('$_run-$i'),
            index: i + 4,
            child: Opacity(
              opacity: t.enabled ? 1 : .45,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Stack(clipBehavior: Clip.none, children: [
                  RoundIcon(t.icon, t.enabled ? t.onTap : null,
                      size: 54,
                      tip: t.label,
                      color: t.active ? def.color : (t.color ?? Colors.white),
                      iconColor: t.active ? Colors.white : Pal.ink),
                  if (t.badge != null)
                    Positioned(
                      right: -5,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        constraints: const BoxConstraints(minWidth: 22),
                        decoration: BoxDecoration(color: Pal.ink, borderRadius: BorderRadius.circular(12)),
                        child: Label(t.badge!, size: 12, color: Colors.white),
                      ),
                    ),
                ]),
                const SizedBox(height: 1),
                SizedBox(
                    width: 84,
                    child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Label(t.label, size: 12, color: _onBg)))),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _toastBox() => Align(
        alignment: const Alignment(0, .62),
        child: IgnorePointer(
          child: DropIn(
            index: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: Pal.ink, borderRadius: BorderRadius.circular(20)),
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
          color: alpha(Pal.ink, .62 * easeOut(t * 4)),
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
                            c.drawPath(starPath(p + const Offset(0, 3), rad * k), fill(const Color(0xFFE59A12)));
                            c.drawPath(starPath(p, rad * k), fill(Pal.sun));
                          }
                        }
                      }, live: true),
                    ),
                  ),
                Label(r.title, size: 30),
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
                    color: alpha(Pal.ink, .7)),
                if (r.coins > 0) ...[
                  const SizedBox(height: 14),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const CoinIcon(size: 26),
                    const SizedBox(width: 7),
                    Label('+${(r.coins * easeOut((t - .55) / .4)).round()}', size: 22, color: const Color(0xFFC77F08)),
                  ]),
                ],
                if (r.won && !widget.twoPlayers) ...[const SizedBox(height: 14), WaveStrip(from: _level + 1, color: def.color)],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: PressButton(
                    color: good ? Pal.mint : def.color,
                    onTap: t < .3 ? null : (good ? _next : _restart),
                    child: Label(
                        widget.twoPlayers
                            ? 'Next round'
                            : r.won
                                ? 'Next level'
                                : 'Try again',
                        size: 20,
                        color: Colors.white),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Label('Back to menu', size: 15, color: alpha(Pal.ink, .6))),
              ]),
            ),
          ),
        ),
      ),
    );
  }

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
      _ => shade(def.color, -.12),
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
    text(c, widget.twoPlayers ? 'Round $_level' : 'Level $_level', m, 46, alpha(Colors.white, a), scale: .7 + .3 * pop);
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

class HelpSheet extends StatelessWidget {
  const HelpSheet({super.key, required this.def});
  final GameDef def;

  @override
  Widget build(BuildContext context) => Sheet(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
              width: 130, height: 110, child: ColoredBox(color: def.color, child: CustomPaint(painter: PaintFn(def.thumb)))),
        ),
        const SizedBox(height: 12),
        Label(def.title, size: 24),
        const SizedBox(height: 10),
        for (final (i, h) in def.howTo.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: def.color, shape: BoxShape.circle),
                  child: Label('${i + 1}', size: 13, color: Colors.white)),
              const SizedBox(width: 10),
              Expanded(child: Label(h, size: 15.5, bold: false, align: TextAlign.left)),
            ]),
          ),
        const SizedBox(height: 14),
        SizedBox(
            width: double.infinity,
            child: PressButton(
                color: Pal.mint,
                onTap: () => Navigator.of(context).pop(),
                child: const Label('Got it', size: 19, color: Colors.white))),
      ]);
}
