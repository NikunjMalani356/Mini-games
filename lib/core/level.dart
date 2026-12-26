import 'dart:math';

/// The four modes the player picks from before a game starts.
enum Difficulty {
  easy('Easy', 0.00, 0.34),
  medium('Medium', 0.24, 0.58),
  hard('Hard', 0.46, 0.80),
  expert('Extra Hard', 0.68, 1.00);

  const Difficulty(this.label, this.lo, this.hi);
  final String label;

  /// Intensity range this mode covers, from its first level to its late levels.
  final double lo, hi;
}

/// Shape of one level inside the difficulty wave.
enum LevelKind {
  normal('Level'),
  hard('Hard level'),
  superHard('Super hard'),
  relax('Relax level');

  const LevelKind(this.label);
  final String label;
}

/// Everything a game needs to build one level. The same spec always builds
/// the same level, on every device.
class LevelSpec {
  LevelSpec(this.gameId, this.diff, this.level, {this.ease = 0, this.attempt = 0, this.twoPlayers = false});

  final String gameId;
  final Difficulty diff;
  final int level;

  /// Help given after repeated losses on the same level (0..0.2).
  final double ease;

  /// Changes after a few failed tries, so a stuck player gets a fresh board.
  final int attempt;
  final bool twoPlayers;

  /// Wave: warm up, build, HARD, relax, build, HARD, relax, ...
  /// Every third peak is a super hard one. A hard level is always followed by
  /// a relax level so the player can rest before the next climb.
  static LevelKind kindOf(int level) {
    if (level < 3) return LevelKind.normal;
    final p = (level - 3) % 3;
    if (p == 0) return ((level - 3) ~/ 3) % 3 == 2 ? LevelKind.superHard : LevelKind.hard;
    return p == 1 ? LevelKind.relax : LevelKind.normal;
  }

  LevelKind get kind => kindOf(level);

  /// Long term growth inside a mode: quick at first, then flattening.
  double get growth => 1 - exp(-(level - 1) / 22);

  /// Intensity 0..1 used by every game to size boards, bots and targets.
  double get t {
    final base = diff.lo + (diff.hi - diff.lo) * growth;
    final wave = switch (kind) {
      LevelKind.normal => 0.0,
      LevelKind.hard => 0.09,
      LevelKind.superHard => 0.15,
      LevelKind.relax => -0.13,
    };
    return (base + wave - ease).clamp(0.0, 1.0);
  }

  int get seed {
    var h = 17;
    for (final c in '$gameId/${diff.name}/$level/$attempt'.codeUnits) {
      h = (h * 31 + c) % 1000000007;
    }
    return h;
  }

  /// Integer between [a] (easiest) and [b] (hardest).
  int lerpInt(num a, num b) => (a + (b - a) * t).round();
  double lerp(num a, num b) => a + (b - a) * t;
}
