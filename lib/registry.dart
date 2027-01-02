import 'package:flutter/foundation.dart';
import 'core/game.dart';
import 'games/arrow_escape.dart';
import 'games/bouncy_tower.dart';
import 'games/box_cut.dart';
import 'games/checkers.dart';
import 'games/color_blocks.dart';
import 'games/dots_boxes.dart';
import 'games/fruit_merge.dart';
import 'games/game_2048.dart';
import 'games/guess_face.dart';
import 'games/land_grab.dart';
import 'games/mancala.dart';
import 'games/maze_paint.dart';
import 'games/memory.dart';
import 'games/nonogram.dart';
import 'games/number_match.dart';
import 'games/number_merge.dart';
import 'games/number_sums.dart';
import 'games/nuts_bolts.dart';
import 'games/pet_parade.dart';
import 'games/ping_pong.dart';
import 'games/pool.dart';
import 'games/ring_escape.dart';
import 'games/sea_battle.dart';
import 'games/sky_dodge.dart';
import 'games/sliding.dart';
import 'games/snakes.dart';
import 'games/soccer.dart';
import 'games/spider.dart';
import 'games/sudoku.dart';
import 'games/tic_tac_toe.dart';
import 'games/tile_match.dart';
import 'games/trap_door.dart';
import 'games/wood_blocks.dart';
import 'games/wild_wheels.dart';
import 'games/word_guess.dart';

/// Every game in the collection, in menu order.
const allGames = <GameDef>[
  petsDef,
  sudokuDef,
  towerDef,
  matchDef,
  poolDef,
  soccerDef,
  nonogramDef,
  tilesDef,
  shikakuDef,
  g2048Def,
  ticDef,
  sumsDef,
  spiderDef,
  arrowsDef,
  snakesDef,
  landDef,
  skyDef,
  pongDef,
  colorBlocksDef,
  mergeDef,
  ringsDef,
  trapsDef,
  // Hidden for now: everything from here on.
  wheelsDef,
  nutsDef,
  mazeDef,
  faceDef,
  fruitDef,
  checkersDef,
  memoryDef,
  slidingDef,
  woodBlocksDef,
  dotsDef,
  mancalaDef,
  wordDef,
  seaDef,
];

/// For now the menu ends with Trap Door. Set this to false to show all games.
const hideRest = true;

/// The games that the menu shows.
final menuGames = hideRest ? allGames.sublist(0, allGames.indexOf(trapsDef) + 1) : allGames;

/// The current version of [d]. Screens that are already open keep the object
/// they were given, so after a hot reload they would show old texts and colors.
GameDef liveDef(GameDef d) => kDebugMode ? allGames.firstWhere((g) => g.id == d.id, orElse: () => d) : d;
