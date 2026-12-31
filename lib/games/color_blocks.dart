import 'dart:math';
import 'package:flutter/material.dart';
import '../core/draw.dart';
import '../core/game.dart';
import 'block_board.dart';

const colorBlocksDef = GameDef(
  id: 'colorblocks',
  title: 'Block Blast',
  color: Color(0xFF7A4DE8),
  card: Color(0xFF3A2743),
  ink: Color(0xFFFFBE2E),
  goal: 'Fill lines and beat your best score',
  howTo: [
    'Drag a piece from the bottom onto the board.',
    'A full row or column clears. Clear several in a row for a combo.',
    'A combo lives on if you clear again within three pieces.',
    'The game ends when no piece fits any more.',
  ],
  create: ColorBlocks.new,
  thumb: _thumb,
  pops: true,
  wide: true,
  endless: true,
  pointsPerCoin: 20,
);

const _tones = [
  Color(0xFFE1332A), Color(0xFF2756A4), Color(0xFFFCBB19), Color(0xFF81DD3A), Color(0xFF9A45CF), Color(0xFFFC720F), Color(0xFF16B3C4), //
];

class ColorBlocks extends BlockBoard {
  @override
  int get n => 8;
  @override
  bool get boxes => false;
  @override
  Color get bg => const Color(0xFF3A2743);
  @override
  Color get boardColor => const Color(0xFF1A0F1F);
  @override
  Color cellColor(int x, int y) => const Color(0xFF271930);
  @override
  double get blockRound => .04;
  @override
  Color blockTone(int color) => _tones[color % 7];
  @override
  void drawBlock(Canvas c, Rect r, int color) => block(c, r, _tones[color % 7]);

  /// The pieces get more awkward as the score grows.
  @override
  double get heat => min(1, spec.diff.index * .22 + score / 3500);
  @override
  int get patience => 2;

  @override
  void setUp() => prefill(const [0.0, .1, .16, .22][spec.diff.index]);

  @override
  bool get goalReached => false;
  @override
  String get winNote => '';
  @override
  String get endNote => '$cleared lines in $turns turns';
  @override
  int get softScore => score;
  @override
  List<Chip2> chips() => [Chip2('Score', '$score', color: Pal.sun), Chip2('Lines', '$cleared')];
}

/// Big blocks from edge to edge and a piece that floats down into the gap.
void _thumb(Canvas c, Size s) {
  flatArt = false; // This picture is the game itself, slanted edges included.
  const red = Color(0xFFFF4539), blue = Color(0xFF2E86FF), violet = Color(0xFFB04DFF), green = Color(0xFF72CE3A), gold = Color(0xFFFFB81F);
  final u = min(s.width, s.height * 1.15) / 4;
  c.translate(s.width / 2 - u * 2, s.height - u * 3);
  Rect cell(num x, num y) => Rect.fromLTWH(x * u, y * u, u, u);
  // Four columns fill the card. A wide picture shows more on both sides.
  const stack = [
    (0, 0, red), (0, 1, red), (0, 2, violet), (1, 1, violet), (1, 2, violet), (2, 2, blue), (3, 1, blue), (3, 2, blue), //
    (-1, 1, green), (-1, 2, green), (-2, 2, green), (4, 0, green), (4, 1, green), (4, 2, red), (5, 2, red), (5, 1, red), (-2, 1, blue), (-3, 2, blue),
    (6, 2, violet), (-4, 2, red), (7, 2, violet), (7, 1, violet), (-4, 1, red), (-5, 2, red), (8, 2, green), (-6, 2, violet), (9, 2, green),
  ];
  if (artBack) {
    for (final (x, y, col) in stack) block(c, cell(x, y), col);
  }
  const piece = [(1, 0), (2, 0), (3, 0), (2, 1)];
  final lift = Offset(artSplit ? .2 : -.24, -.42);
  // Its shadow lies where the piece is going to land.
  if (artBack) {
    for (final (x, y) in piece) rr(c, cell(x + .05, y + .04), u * .05, const Color(0x80140A1C));
  }
  if (!artFront) return;
  for (final (x, y) in piece) rr(c, cell(x + lift.dx, y + lift.dy).inflate(u * .03), u * .07, const Color(0xFF1A0F1F));
  for (final (x, y) in piece) block(c, cell(x + lift.dx, y + lift.dy), gold);
}
