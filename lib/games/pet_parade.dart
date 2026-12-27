import 'package:flutter/material.dart';
import '../core/art.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/pets.dart';

const petsDef = GameDef(
  id: 'pets',
  title: 'Pet Parade',
  color: Color(0xFFF4739E),
  card: Color(0xFFFAF3E3),
  ink: Color(0xFFD5467C),
  goal: 'Find the one spot for every pet',
  howTo: [
    'Each row, column and color area holds exactly one pet.',
    'Pets never touch each other, not even at a corner.',
    'Tap once to mark a cell with a cross, tap again to place a pet. Drag to cross out many cells.',
  ],
  create: PetsGame.new,
  thumb: _thumb,
);

const _areas = [
  Color(0xFFFFADAD), Color(0xFFFFD6A5), Color(0xFFFDF08C), Color(0xFFB9F0B4), Color(0xFF9BE7E3), //
  Color(0xFFA5C8FF), Color(0xFFCDB8FF), Color(0xFFFFC0EC), Color(0xFFD9C7B0), Color(0xFFC4CDDC),
];

class PetsGame extends MiniGame {
  late Pets z;
  late Grid g;
  late List<int> st; // 0 empty, 1 cross, 2 pet, 3 automatic cross
  late List<double> pop;
  int _lives = 3, _drag = -1, _wrong = -1;
  double _wrongAt = -9;
  bool _painted = false;
  final _undo = <List<int>>[];

  @override
  Color get bg => const Color(0xFFFFE3EC);
  @override
  int get lives => _lives;
  @override
  int get maxLives => 3;

  @override
  void start() {
    z = Pets.generate(rng, spec.lerpInt(5, 10));
    st = List.filled(z.n * z.n, 0);
    pop = List.filled(z.n * z.n, 1);
  }

  @override
  void layout() => g = Grid.fit(size, z.n, z.n, pad: 16);

  @override
  List<Chip2> chips() => [Chip2('Pets', '${st.where((s) => s == 2).length} / ${z.n}', color: const Color(0xFFD6336C))];

  void _set(int i, int v) {
    st[i] = v;
    pop[i] = 0;
  }

  @override
  void onDown(Offset p) {
    _drag = g.hit(p);
    _painted = false;
  }

  @override
  void onMove(Offset p) {
    final i = g.hit(p);
    if (i < 0 || _drag < 0) return;
    if (i != _drag && !_painted) {
      _undo.add([...st]);
      _painted = true;
      if (st[_drag] == 0) _set(_drag, 1);
    }
    if (_painted && st[i] == 0) {
      _set(i, 1);
      sfx(Sfx.tick);
    }
  }

  @override
  void onUp(Offset p) {
    final i = g.hit(p);
    if (_painted || i < 0 || i != _drag) return;
    if (st[i] == 0 || st[i] == 3) {
      _undo.add([...st]);
      if (st[i] == 3) return _place(i);
      _set(i, 1);
      sfx(Sfx.tap);
    } else if (st[i] == 1) {
      _undo.add([...st]);
      _place(i);
    }
    refresh();
  }

  void _place(int i) {
    final n = z.n, r = i ~/ n;
    if (z.solution[r] != i % n) {
      _wrong = i;
      _wrongAt = time;
      _set(i, 1);
      _lives--;
      sfx(Sfx.wrong);
      buzz(2);
      fx.shake(9);
      if (_lives == 0) after(.5, () => lose('That pet had another spot'));
      refresh();
      return;
    }
    _set(i, 2);
    sfx(Sfx.merge(st.where((s) => s == 2).length + 1));
    buzz(1);
    fx.burst(g.ofIndex(i).center, _areas[z.region[i]], stars: true);
    for (var j = 0; j < n * n; j++) {
      if (st[j] != 0) continue;
      final dr = (j ~/ n - r).abs(), dc = (j % n - i % n).abs();
      if (dr == 0 || dc == 0 || z.region[j] == z.region[i] || (dr < 2 && dc < 2)) {
        st[j] = 3;
        pop[j] = -.05 * (dr + dc);
      }
    }
    if (st.where((s) => s == 2).length == n) {
      after(.35, () => win(stars: _lives, note: 'Every pet found a home'));
    }
    refresh();
  }

  @override
  bool hint() {
    for (final r in List.generate(z.n, (i) => i)..shuffle()) {
      final i = r * z.n + z.solution[r];
      if (st[i] == 2) continue;
      _undo.add([...st]);
      _place(i);
      return true;
    }
    return false;
  }

  @override
  List<Tool> tools() => [
        Tool(Icons.undo_rounded, 'Undo', () {
          if (_undo.isEmpty || over) return;
          st = _undo.removeLast();
          sfx(Sfx.undo);
          refresh();
          wake();
        }, enabled: _undo.isNotEmpty),
        hintTool(),
      ];

  @override
  void update(double dt) {
    for (var i = 0; i < pop.length; i++) {
      if (pop[i] < 1) pop[i] = (pop[i] + dt / .28).clamp(-1, 1).toDouble();
    }
  }

  @override
  void paint(Canvas c) {
    final n = z.n, cell = g.cell;
    rr(c, g.rect.inflate(8), 20, alpha(Colors.white, clamp01(time * 3)));
    for (var i = 0; i < n * n; i++) {
      final k = appear(i % n + i ~/ n, step: .035);
      if (k <= 0) continue;
      final r = g.ofIndex(i), col = _areas[z.region[i]];
      at(c, r.center, k, () {
        final b = Rect.fromCenter(center: Offset.zero, width: cell - 3, height: cell - 3);
        rr(c, b, cell * .17, shade(col, -.12));
        rr(c, Rect.fromLTRB(b.left, b.top, b.right, b.bottom - cell * .05), cell * .17, col);
        if (i == _wrong && time - _wrongAt < .8) rr(c, b, cell * .17, alpha(Pal.red, .8 * (1 - (time - _wrongAt) / .8)));
      });
      final s = pop[i];
      if (s <= 0) continue;
      if (st[i] == 1) cross(c, r.center, cell * .16 * backOut(s), shade(col, -.55), cell * .075);
      if (st[i] == 3) c.drawCircle(r.center, cell * .065 * s, fill(shade(col, -.4)));
      if (st[i] == 2) {
        final hop = over ? -((time * 5 + i).remainder(3) < 1 ? 5 : 0).toDouble() : 0.0;
        pet(c, r.center + Offset(0, cell * .03 + hop), cell * .36 * backOut(s), z.region[i]);
      }
    }
  }
}

void _thumb(Canvas c, Size s) {
  c.save();
  c.translate(s.width * .5, s.height * .52);
  c.rotate(-.2);
  final k = s.width * .3;
  const a = [0, 0, 3, 5, 3, 3, 5, 5, 6];
  for (var i = 0; i < 9; i++) {
    final o = Offset((i % 3 - 1) * k, (i ~/ 3 - 1) * k);
    rr(c, Rect.fromCenter(center: o, width: k * .93, height: k * .93), k * .18, _areas[a[i]]);
    if (i == 1) pet(c, o, k * .35, 0);
    if (i == 3) pet(c, o, k * .35, 3);
    if (i == 8) pet(c, o, k * .35, 1);
    if ([0, 4, 5, 7].contains(i)) cross(c, o, k * .15, shade(_areas[a[i]], -.5), k * .07);
  }
  c.restore();
}
