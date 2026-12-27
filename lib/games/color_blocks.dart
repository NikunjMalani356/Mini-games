import 'package:flutter/material.dart';
import '../core/draw.dart';
import '../core/game.dart';
import 'block_board.dart';

const colorBlocksDef = GameDef(
  id: 'colorblocks',
  title: 'Color Blocks',
  color: Color(0xFF7A4DE8),
  card: Color(0xFF382845),
  ink: Color(0xFFFFBE2E),
  goal: 'Fill lines and collect the gems',
  howTo: [
    'Drag a piece from the bottom onto the board.',
    'A full row or column clears. Clear several in a row for a combo.',
    'Collect all gems by clearing the lines they sit in.',
  ],
  create: ColorBlocks.new,
  thumb: _thumb,
);

const _tones = [Pal.coral, Pal.sky, Pal.sun, Pal.green, Pal.violet, Pal.orange, Pal.pink];

class ColorBlocks extends BlockBoard {
  int _gems = 0, _got = 0;

  @override
  int get n => 8;
  @override
  bool get boxes => false;
  @override
  Color get bg => const Color(0xFF332A66);
  @override
  Color get boardColor => const Color(0xFF241D4B);
  @override
  Color cellColor(int x, int y) => const Color(0xFF30275F);
  @override
  Color blockTone(int color) => _tones[color % 7];
  @override
  void drawBlock(Canvas c, Rect r, int color) => block(c, r, _tones[color % 7]);

  @override
  void setUp() {
    _gems = spec.lerpInt(4, 18);
    prefill(.14 + spec.t * .24);
    final full = [for (var i = 0; i < n * n; i++) if (board[i] >= 0) i]..shuffle(rng);
    _gems = _gems.clamp(1, full.length);
    for (final i in full.take(_gems)) gems[i] = true;
  }

  @override
  void onCell(int i) {
    if (!gems[i]) return;
    _got++;
    fx.burst(g.ofIndex(i).center, const Color(0xFF8EE7FF), stars: true, n: 8);
  }

  @override
  bool get goalReached => _got >= _gems;
  @override
  int stars() => turns <= _gems * 1.6 + 6 ? 3 : (turns <= _gems * 2.6 + 12 ? 2 : 1);
  @override
  String get winNote => 'All $_gems gems in $turns turns';
  @override
  List<Chip2> chips() => [Chip2('Gems', '$_got / $_gems', color: const Color(0xFF5BD5F5)), Chip2('Score', '$score')];
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .19, o = Offset(s.width / 2 - u * 2, s.height * .94 - u * 4);
  const m = ['.....', 'vv..c', 'vgg.c', 'sssoo'];
  const k = {'v': 2, 'c': 0, 'g': 3, 's': 1, 'o': 5};
  for (var y = 0; y < 4; y++) {
    for (var x = 0; x < 4; x++) {
      final ch = m[y][x == 3 ? 4 : x];
      if (k[ch] != null) block(c, Rect.fromLTWH(o.dx + x * u, o.dy + y * u, u, u), _tones[k[ch]!]);
    }
  }
  c.save();
  c.translate(s.width * .58, s.height * .26);
  c.rotate(.18);
  for (final (x, y) in [(-1, 0), (0, 0), (0, 1), (1, 0)]) block(c, Rect.fromLTWH((x - .5) * u, (y - .5) * u, u, u), Pal.pink);
  c.restore();
}
