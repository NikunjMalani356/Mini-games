import 'package:flutter/material.dart';
import '../core/draw.dart';
import '../core/game.dart';
import 'block_board.dart';

const woodBlocksDef = GameDef(
  id: 'woodblocks',
  title: 'Wood Blocks',
  color: Color(0xFFB5713C),
  card: Color(0xFF7E535D),
  ink: Color(0xFFFEC279),
  goal: 'Fill rows, columns and squares',
  howTo: [
    'Drag a piece from the bottom onto the board.',
    'Full rows, columns and 3 by 3 squares all clear.',
    'Reach the target score before you run out of room.',
  ],
  create: WoodBlocks.new,
  thumb: _thumb,
);

const _wood = [Color(0xFFE8B275), Color(0xFFD9985A), Color(0xFFF0C38D), Color(0xFFCF8A4C), Color(0xFFE2A765), Color(0xFFD69F6B), Color(0xFFEDBA80)];

void _plank(Canvas c, Rect r, int color) {
  if (flatArt) return block(c, r, const Color(0xFFFEC279));
  final col = _wood[color % 7], b = r.deflate(r.width * .03);
  tile(c, b, b.width * .13, col, depth: .1, shine: false);
  c.save();
  c.clipRect(b);
  final p = stroke(alpha(const Color(0xFF7A4A22), .28), b.width * .03);
  for (final (i, y) in [.22, .47, .7].indexed) {
    c.drawPath(
        Path()
          ..moveTo(b.left + b.width * .1, b.top + b.height * y)
          ..quadraticBezierTo(b.center.dx, b.top + b.height * (y + ((i + color).isEven ? .1 : -.1)), b.right - b.width * .1, b.top + b.height * y),
        p);
  }
  c.restore();
}

class WoodBlocks extends BlockBoard {
  late int _target;

  @override
  int get n => 9;
  @override
  bool get boxes => true;
  @override
  Color get bg => const Color(0xFF6A3F25);
  @override
  Color get boardColor => const Color(0xFF4A2A17);
  @override
  Color cellColor(int x, int y) => (x ~/ 3 + y ~/ 3).isEven ? const Color(0xFF7D5033) : const Color(0xFF6B4228);
  @override
  Color blockTone(int color) => _wood[color % 7];
  @override
  void drawBlock(Canvas c, Rect r, int color) => _plank(c, r, color);

  @override
  void setUp() {
    _target = spec.lerpInt(8, 60) * 10;
    prefill(spec.t * .22);
  }

  @override
  bool get goalReached => score >= _target;
  @override
  int stars() => turns < _target / 7.5 ? 3 : (turns < _target / 5.5 ? 2 : 1);
  @override
  String get winNote => '$score points in $turns turns';
  @override
  List<Chip2> chips() => [Chip2('Target', '$_target', color: Pal.sun), Chip2('Score', '$score'), Chip2('Best', '${host.best}')];
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .2, o = Offset(s.width / 2 - u * 2, s.height / 2 - u * 2);
  c.save();
  c.translate(s.width / 2, s.height / 2);
  c.rotate(-.14);
  c.translate(-s.width / 2, -s.height / 2);
  rr(c, (o & Size(u * 4, u * 4)).inflate(6), 12, const Color(0xFF4A2A17));
  const m = ['.##.', '####', '#..#', '#.##'];
  for (var i = 0; i < 16; i++) {
    final r = Rect.fromLTWH(o.dx + i % 4 * u, o.dy + i ~/ 4 * u, u, u);
    m[i ~/ 4][i % 4] == '#' ? _plank(c, r, i) : rr(c, r.deflate(1.5), 4, const Color(0xFF7D5033));
  }
  c.restore();
}
