import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_games/core/level.dart';
import 'package:mini_games/logic/arrows.dart';
import 'package:mini_games/logic/checkers.dart';
import 'package:mini_games/logic/dots.dart';
import 'package:mini_games/logic/mancala.dart';
import 'package:mini_games/logic/maze_paint.dart';
import 'package:mini_games/logic/nonogram.dart';
import 'package:mini_games/logic/number_match.dart';
import 'package:mini_games/logic/number_sums.dart';
import 'package:mini_games/logic/nuts.dart';
import 'package:mini_games/logic/pets.dart';
import 'package:mini_games/logic/rings.dart';
import 'package:mini_games/logic/shikaku.dart';
import 'package:mini_games/logic/spider.dart';
import 'package:mini_games/logic/sudoku.dart';
import 'package:mini_games/logic/tic.dart';
import 'package:mini_games/logic/traps.dart';
import 'package:mini_games/logic/words.dart';

void main() {
  Iterable<Random> seeds(int n) => Iterable.generate(n, Random.new);

  group('levels', () {
    test('a relax level follows every hard level', () {
      for (var l = 1; l < 200; l++) {
        final k = LevelSpec.kindOf(l);
        if (k == LevelKind.hard || k == LevelKind.superHard) expect(LevelSpec.kindOf(l + 1), LevelKind.relax);
      }
    });

    test('hard levels are tougher than the levels around them', () {
      for (final d in Difficulty.values) {
        for (var l = 3; l < 60; l++) {
          final s = LevelSpec('x', d, l);
          if (s.kind == LevelKind.hard) {
            expect(s.t, greaterThan(LevelSpec('x', d, l - 1).t));
            expect(LevelSpec('x', d, l + 1).t, lessThan(s.t));
          }
        }
      }
    });

    test('modes and late levels get harder', () {
      for (var i = 1; i < 4; i++) {
        expect(LevelSpec('x', Difficulty.values[i], 5).t, greaterThan(LevelSpec('x', Difficulty.values[i - 1], 5).t));
      }
      expect(LevelSpec('x', Difficulty.easy, 50).t, greaterThan(LevelSpec('x', Difficulty.easy, 2).t));
    });

    test('the same level always has the same seed', () {
      expect(LevelSpec('a', Difficulty.hard, 7).seed, LevelSpec('a', Difficulty.hard, 7).seed);
      expect(LevelSpec('a', Difficulty.hard, 7).seed, isNot(LevelSpec('a', Difficulty.hard, 8).seed));
    });
  });

  group('puzzles can always be solved', () {
    test('rings', () {
      for (final d in Difficulty.values) {
        for (var l = 1; l <= 60; l++) {
          final s = LevelSpec('rings', d, l), b = Rings.generate(Random(s.seed), s.t);
          expect(b.solvable(), true);
          expect(b.left, b.list.length);
        }
      }
    });

    test('every trap door level can be reached', () {
      for (final d in Difficulty.values) {
        for (var l = 1; l <= 60; l++) {
          final s = LevelSpec('traps', d, l);
          final (w, keys) = TrapWorld.generate(Random(s.seed), s.t, l);
          for (final k in keys) w.step(k ~/ 2 - 1, k.isOdd);
          expect(w.won, true);
        }
      }
    });

    test('nuts', () {
      for (final r in seeds(20)) {
        for (final n in [3, 7, 10]) {
          final b = Nuts.generate(r, n, 2), path = Nuts.solve(b);
          expect(path, isNotNull);
          for (final (i, j) in path!) {
            expect(Nuts.canMove(b, i, j), isTrue);
            final k = Nuts.count(b, i, j), c = b[i].last;
            b[i].length -= k;
            b[j].addAll(List.filled(k, c));
          }
          expect(Nuts.solved(b), isTrue);
        }
      }
    });

    test('pets have one solution', () {
      for (final r in seeds(15)) {
        for (final n in [5, 7, 9]) expect(Pets.generate(r, n).count(2), 1);
      }
    });

    test('arrows clear in any order of free arrows', () {
      for (final r in seeds(15)) {
        final a = Arrows.generate(r, 9, 12, 8, .9);
        while (a.list.isNotEmpty) {
          final free = a.list.where(a.free).toList();
          expect(free, isNotEmpty);
          a.list.remove(free[r.nextInt(free.length)]);
        }
      }
    });

    test('paint mazes never trap the ball', () {
      for (final r in seeds(20)) {
        final m = MazePaint.generate(r, 7, 9, 12), painted = {m.start};
        var p = m.start, n = 0;
        while (m.nextMove(p, painted) >= 0) {
          final s = m.slide(p, m.nextMove(p, painted));
          painted.addAll(s);
          p = s.last;
          expect(++n, lessThan(300));
        }
        expect(painted.length, m.floor.where((f) => f).length);
      }
    });

    test('pictures need no guessing', () {
      for (final e in Nonogram.pictures.entries) {
        expect(Nonogram(10, [for (final l in e.value) for (final ch in l.split('')) ch == '#'], e.key).lineSolvable(), isTrue, reason: e.key);
      }
      for (final r in seeds(10)) for (final n in [5, 8, 12]) expect(Nonogram.generate(r, n, 1).lineSolvable(), isTrue);
    });

    test('box cut has one solution', () {
      for (final r in seeds(15)) for (final n in [5, 7, 9]) expect(Shikaku.generate(r, n, n, 10).solutions(2), 1);
    });

    test('spider deals can be won', () {
      for (var i = 0; i < 6; i++) {
        final (sets, suits) = SpiderTable.tiers[i];
        for (final seed in SpiderTable.winnable[i].take(3)) {
          final t = SpiderTable.deal(seed, sets, suits), plan = SpiderTable.solve(t, sets, width: 25, maxSteps: 320);
          expect(plan, isNotNull, reason: 'tier $i seed $seed');
          for (final (a, k, b) in plan!) a < 0 ? t.dealRow() : t.move(a, k, b);
          expect(t.done, sets);
          expect(t.cols.every((c) => c.isEmpty), isTrue);
        }
      }
    });

    test('sudoku has one solution', () {
      for (final r in seeds(6)) for (final c in [50, 30, 24]) expect(Sudoku.solutions(Sudoku.generate(r, c).puzzle), 1);
    });

    test('number sums need no guessing', () {
      for (final r in seeds(15)) for (final n in [3, 5, 8]) expect(NumberSums.generate(r, n, 9).unsolved(), isEmpty);
    });

    test('number match goals are reachable', () {
      for (final r in seeds(10)) expect(NumberMatch.simulate(NumberMatch.deal(r, 36), 3, r), greaterThan(24));
    });
  });

  group('words', () {
    test('every answer is a known word', () {
      for (final w in Words.answers()) {
        expect(w.length, 5);
        expect(Words.known(w), isTrue, reason: w);
      }
    });
    test('repeated letters are marked once', () {
      expect(Words.mark('LLAMA', 'LABEL'), [2, 1, 1, 0, 0]);
      expect(Words.mark('GREAT', 'GREAT'), [2, 2, 2, 2, 2]);
    });
  });

  group('bots', () {
    test('a strong tic tac toe bot never loses on the small board', () {
      for (final r in seeds(12)) {
        final t = Tic(3, 3);
        var p = 1;
        while (t.line() == null && !t.full) {
          t.b[t.think(p, p == 1 ? 0 : 1, r)] = p;
          p = 3 - p;
        }
        expect(t.line() == null ? 0 : t.b[t.line()!.first], isNot(1));
      }
    });

    test('jumps are mandatory in checkers', () {
      final b = List.filled(64, 0)
        ..[44] = 1
        ..[35] = -1
        ..[40] = 1;
      final m = Checkers.from(b).moves(1);
      expect(m.length, 1);
      expect(m.first.taken, [35]);
      expect(Checkers.from(b).play(m.first).count(-1), 0);
    });

    test('dots and boxes always hands out every box', () {
      for (final r in seeds(8)) {
        final d = Dots(3, 4);
        var p = 1;
        while (!d.full) {
          if (d.play(d.think(r.nextDouble(), r), p).isEmpty) p = 3 - p;
        }
        expect(d.count(1) + d.count(2), 12);
      }
    });

    test('mancala never loses a stone', () {
      for (final r in seeds(8)) {
        final m = Mancala(4);
        var s = 0;
        while (!m.over) s = m.play(m.think(s, r.nextDouble(), r)).$1;
        m.sweep();
        expect(m.p[6] + m.p[13], 48);
      }
    });
  });
}
