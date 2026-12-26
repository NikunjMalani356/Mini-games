import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_games/core/game.dart';
import 'package:mini_games/core/level.dart';
import 'package:mini_games/core/store.dart';
import 'package:mini_games/registry.dart';
import 'package:mini_games/screens/game_screen.dart';
import 'package:mini_games/screens/home_screen.dart';

/// Opens every game in every mode, lets it run and plays a few moves.
void main() {
  test('thirty games with unique ids', () {
    expect(allGames.length, 30);
    expect({for (final g in allGames) g.id}.length, 30);
  });

  testWidgets('the menu opens', (t) async {
    await t.pumpWidget(const MaterialApp(home: HomeScreen()));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Mini Games'), findsOneWidget);
  });

  for (final def in allGames) {
    testWidgets('${def.title} runs in all modes', (t) async {
      t.view.physicalSize = const Size(1080, 2280);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Store.markSeen(def.id);
      for (final (i, d) in Difficulty.values.indexed) {
        late MiniGame game;
        await t.pumpWidget(MaterialApp(
          home: GameScreen(key: ValueKey(d), def: def, diff: d, startLevel: const [1, 6, 12, 40][i], onGame: (g) => game = g),
        ));
        for (var k = 0; k < 70; k++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        for (var move = 0; move < 4; move++) {
          if (!game.over) game.hint();
          for (var k = 0; k < 20; k++) {
            await t.pump(const Duration(milliseconds: 50));
          }
        }
        expect(t.takeException(), isNull);
        expect(game.time, greaterThan(1));
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }
}
