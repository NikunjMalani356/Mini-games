import 'package:flutter/material.dart';
import '../core/draw.dart';
import '../core/game.dart';

const p1Color = Pal.coral, p2Color = Pal.sky;

/// Shared turn handling for the two-sided games. Side 1 is the player at the
/// bottom, side 2 is the bot or the second player.
mixin Versus on MiniGame {
  int turn = 1;
  bool busy = false;

  @override
  bool get versus => true;

  int scoreOf(int side);
  void botMove();

  String get name1 => twoPlayers ? 'Red' : 'You';
  String get name2 => twoPlayers ? 'Blue' : 'Bot';

  /// May the person holding the phone act now?
  bool get canTouch => ready && !busy && (twoPlayers || turn == 1);

  void passTo(int side, {double wait = .55}) {
    turn = side;
    refresh();
    if (side == 2 && !twoPlayers && !over) {
      busy = true;
      after(wait, () {
        if (over) return;
        busy = false;
        botMove();
      });
    }
  }

  void finishMatch(int a, int b, {int stars = 3, String? note}) {
    if (a == b) {
      host.draw('$a to $b');
    } else if (twoPlayers) {
      win(note: a > b ? 'Red wins!' : 'Blue wins!');
    } else if (a > b) {
      win(stars: stars, note: note ?? '$a to $b');
    } else {
      lose(note ?? '$a to $b');
    }
  }

  List<Chip2> versusChips([List<Chip2> extra = const []]) => [
        Chip2(name1, '${scoreOf(1)}', color: p1Color, active: turn == 1 && !over),
        ...extra,
        Chip2(name2, '${scoreOf(2)}', color: p2Color, active: turn == 2 && !over),
      ];

  void banner(Canvas c, Offset p) {
    final s = over
        ? ''
        : turn == 1
            ? (twoPlayers ? "Red's turn" : 'Your turn')
            : (twoPlayers ? "Blue's turn" : 'Bot is thinking');
    if (s.isEmpty || time < .6) return;
    final w = textWidth(s, 19) + 40, k = appear(0);
    at(c, p, k, () {
      rr(c, Rect.fromCenter(center: Offset.zero, width: w, height: 38), 19, turn == 1 ? p1Color : p2Color);
      text(c, s, Offset.zero, 19, Colors.white);
    });
  }
}
