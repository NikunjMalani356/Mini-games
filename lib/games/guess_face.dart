import 'dart:math';
import 'package:flutter/material.dart';
import '../core/art.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';

const faceDef = GameDef(
  id: 'faces',
  title: 'Guess the Face',
  color: Color(0xFF8E5BC8),
  card: Color(0xFF91599A),
  ink: Color(0xFFFEBA31),
  goal: "Work out the bot's secret person",
  howTo: [
    'Ask one question per turn. Faces that do not fit turn over by themselves.',
    'Sure who it is? Tap a face, then tap it again to guess.',
    'The bot is looking for your person too, so be quick.',
  ],
  create: FaceGame.new,
  thumb: _thumb,
);

class _Q {
  const _Q(this.label, this.ask, this.test);
  final String label, ask;
  final bool Function(Face f) test;
}

final _questions = [
  _Q('Glasses', 'glasses?', (f) => f.glasses),
  _Q('Hat', 'a hat?', (f) => f.hat),
  _Q('Beard', 'a beard?', (f) => f.beard),
  _Q('Long hair', 'long hair?', (f) => f.long),
  _Q('Earrings', 'earrings?', (f) => f.earrings),
  _Q('Bow', 'a bow?', (f) => f.bow),
  _Q('Black hair', 'black hair?', (f) => f.hair == 0),
  _Q('Brown hair', 'brown hair?', (f) => f.hair == 1),
  _Q('Blond hair', 'blond hair?', (f) => f.hair == 2),
  _Q('Red hair', 'red hair?', (f) => f.hair == 3),
  _Q('White hair', 'white hair?', (f) => f.hair == 4),
];

const _girls = ['Ada', 'Cleo', 'Ella', 'Hana', 'June', 'Lena', 'Nora', 'Pia', 'Rosa', 'Tess', 'Uma', 'Zoe', 'Mia', 'Ivy', 'Faye', 'Gwen'];
const _boys = ['Ben', 'Dan', 'Finn', 'Gus', 'Ivo', 'Kai', 'Milo', 'Otto', 'Max', 'Sam', 'Vic', 'Will', 'Leo', 'Hugo', 'Theo', 'Abe'];

class FaceGame extends MiniGame {
  late List<Face> all;
  late List<bool> up;
  late List<double> flip;
  late int _secret, _mine;
  late Set<int> _botLeft;
  final _asked = <int, bool>{};
  final _botAsked = <int>{};
  late Grid g;
  late List<Rect> _btn;
  int _sel = -1, _turns = 0;
  bool _busy = false, _reveal = false;
  String _say = 'Ask your first question';
  double _sayAt = 0;
  bool _sayBot = true;

  @override
  Color get bg => const Color(0xFF6A3FA0);

  @override
  void start() {
    final n = const [8, 12, 12, 15, 15, 20, 20, 24, 24, 24][(spec.t * 9.6).floor().clamp(0, 9)];
    final seen = <String>{};
    all = [];
    final girls = [..._girls]..shuffle(rng), boys = [..._boys]..shuffle(rng);
    while (all.length < n) {
      final girl = rng.nextBool() ? girls.isNotEmpty : boys.isEmpty;
      final f = Face(
        name: girl ? girls.last : boys.last,
        hair: rng.nextInt(5),
        skin: rng.nextInt(4),
        long: girl ? rng.nextInt(4) > 0 : rng.nextInt(6) == 0,
        glasses: rng.nextInt(5) < 2,
        hat: rng.nextInt(3) == 0,
        beard: !girl && rng.nextInt(5) < 3,
        earrings: girl && rng.nextInt(5) < 3,
        bow: girl && rng.nextInt(5) < 2,
      );
      if (seen.add(_questions.map((q) => q.test(f) ? '1' : '0').join())) {
        all.add(f);
        (girl ? girls : boys).removeLast();
      }
    }
    up = List.filled(n, true);
    flip = List.filled(n, 0);
    _secret = rng.nextInt(n);
    _mine = rng.nextInt(n);
    _botLeft = {for (var i = 0; i < n; i++) i};
  }

  @override
  void layout() {
    final n = all.length, cols = n <= 12 ? 4 : 5;
    final rows = (n / cols).ceil();
    const bh = 36.0;
    final bottom = bh * 3 + 14;
    g = Grid.fit(size, cols, rows, pad: 10, top: 74, bottom: bottom, maxCell: 90);
    _btn = [];
    for (var r = 0; r < 3; r++) {
      final items = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10].sublist(r * 4, min(11, r * 4 + 4));
      final w = [for (final i in items) textWidth(_questions[i].label, 14) + 22];
      final gap = 7.0, sum = w.fold(0.0, (a, b) => a + b) + gap * (w.length - 1);
      final k = min(1.0, (size.width - 12) / sum);
      var x = (size.width - sum * k) / 2;
      for (final (j, _) in items.indexed) {
        _btn.add(Rect.fromLTWH(x, size.height - bottom + 8 + r * bh, w[j] * k, bh - 6));
        x += (w[j] + gap) * k;
      }
    }
  }

  int get _left => up.where((u) => u).length;

  @override
  bool get versus => true;

  @override
  List<Chip2> chips() => [
        Chip2('You', '$_left left', color: Pal.coral, active: !_busy && !over),
        Chip2('Bot', '${_botLeft.length} left', color: Pal.sky, active: _busy && !over),
      ];

  void _speak(String s, {bool bot = true}) {
    _say = s;
    _sayAt = time;
    _sayBot = bot;
    wake(1.5);
  }

  @override
  void onDown(Offset p) {
    if (_busy) return;
    for (final (i, r) in _btn.indexed) if (r.inflate(3).contains(p)) return _ask(i);
    final i = g.hit(p);
    if (i < 0 || i >= all.length || !up[i]) {
      _sel = -1;
      return;
    }
    if (_sel == i) {
      _guess(i);
    } else {
      _sel = i;
      sfx(Sfx.select);
      _speak('Tap again to guess ${all[i].name}', bot: false);
    }
  }

  void _ask(int q) {
    if (_asked.containsKey(q)) return;
    _busy = true;
    _sel = -1;
    _turns++;
    final yes = _questions[q].test(all[_secret]);
    sfx(Sfx.pop);
    buzz();
    _speak('Your person has ${_questions[q].ask}', bot: false);
    after(.7, () {
      _asked[q] = yes;
      _speak(yes ? 'Yes!' : 'No!');
      sfx(yes ? Sfx.star : Sfx.undo);
      var k = 0;
      for (var i = 0; i < all.length; i++) {
        if (!up[i] || _questions[q].test(all[i]) == yes) continue;
        after(.25 + k++ * .06, () {
          up[i] = false;
          sfx(Sfx.flip);
          refresh();
        });
      }
      after(1.2 + k * .06, _bot);
      refresh();
    });
    refresh();
  }

  void _guess(int i) {
    _busy = true;
    _turns++;
    _sel = -1;
    _speak('Is it ${all[i].name}?', bot: false);
    sfx(Sfx.whoosh);
    after(.8, () {
      if (i == _secret) {
        _reveal = true;
        _speak('Yes, you found ${all[i].name}!');
        fx.burst(g.ofIndex(i).center, Pal.sun, stars: true, n: 26, speed: 240);
        sfx(Sfx.combo);
        win(stars: _botLeft.length > 3 ? 3 : (_botLeft.length > 1 ? 2 : 1), note: 'It was ${all[i].name}, found in $_turns turns');
      } else {
        up[i] = false;
        _speak('No, not ${all[i].name}');
        sfx(Sfx.wrong);
        buzz(2);
        fx.shake(8);
        after(1, _bot);
      }
      refresh();
    });
    refresh();
  }

  void _bot() {
    if (over) return;
    final skill = spec.t;
    if (_botLeft.length == 1 || (_botLeft.length == 2 && rng.nextDouble() < skill * .6)) {
      final i = _botLeft.elementAt(rng.nextInt(_botLeft.length));
      _speak('Is it ${all[i].name}?');
      sfx(Sfx.whoosh);
      after(1.1, () {
        if (i == _mine) {
          _reveal = true;
          refresh();
          lose('The bot found ${all[_mine].name}. You were looking for ${all[_secret].name}');
          return;
        }
        _botLeft.remove(i);
        _done('Hmm, not ${all[i].name}. Your turn');
      });
      return;
    }
    final open = [for (var q = 0; q < _questions.length; q++) if (!_botAsked.contains(q)) q]..shuffle(rng);
    int split(int q) {
      final y = _botLeft.where((i) => _questions[q].test(all[i])).length;
      return (y * 2 - _botLeft.length).abs();
    }

    final useful = open.where((q) => split(q) < _botLeft.length).toList();
    var q = useful.isNotEmpty ? useful.first : open.first;
    // Weak bots now and then waste a question.
    if (rng.nextDouble() < .3 + skill * .75) {
      useful.sort((a, b) => split(a) - split(b));
      if (useful.isNotEmpty) q = useful.first;
    } else {
      q = open.first;
    }
    _botAsked.add(q);
    final yes = _questions[q].test(all[_mine]);
    _speak('Has your person got ${_questions[q].ask}');
    sfx(Sfx.pop);
    after(1.25, () {
      _speak(yes ? 'Yes' : 'No', bot: false);
      sfx(Sfx.select);
      after(.6, () {
        _botLeft.removeWhere((i) => _questions[q].test(all[i]) != yes);
        _done('Your turn');
      });
    });
  }

  void _done(String s) {
    _speak(s);
    _busy = false;
    refresh();
  }

  @override
  bool hint() {
    if (_busy) return false;
    final left = [for (var i = 0; i < all.length; i++) if (up[i]) i];
    if (left.length == 1) {
      _guess(left.first);
      return true;
    }
    final open = [for (var q = 0; q < _questions.length; q++) if (!_asked.containsKey(q)) q];
    int split(int q) => (left.where((i) => _questions[q].test(all[i])).length * 2 - left.length).abs();
    open.sort((a, b) => split(a) - split(b));
    _ask(open.first);
    return true;
  }

  @override
  List<Tool> tools() => [hintTool(label: 'Best question')];

  @override
  void update(double dt) {
    for (var i = 0; i < flip.length; i++) flip[i] = approach(flip[i], up[i] || (over && i == _secret) ? 0 : 1, dt, 11);
  }

  @override
  void paint(Canvas c) {
    // Your own card and the talk bubble.
    final k0 = appear(0);
    if (k0 > 0) {
      at(c, const Offset(38, 36), k0, () {
        rr(c, Rect.fromCenter(center: Offset.zero, width: 60, height: 66), 14, p1);
        rr(c, Rect.fromCenter(center: const Offset(0, -5), width: 52, height: 48), 10, const Color(0xFFFFEDE0));
        c.save();
        c.clipRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, -5), width: 52, height: 48), const Radius.circular(10)));
        person(c, const Offset(0, -2), 26, all[_mine], shirt: Pal.coral);
        c.restore();
        text(c, 'You', const Offset(0, 25), 13, Colors.white);
      });
      final b = Rect.fromLTRB(78, 12, size.width - 14, 60);
      final pop = .9 + .1 * backOut((time - _sayAt) / .25);
      at(c, b.center, k0 * pop, () {
        final r = b.shift(-b.center);
        final col = _sayBot ? Colors.white : const Color(0xFFFFE4DC);
        rr(c, r, 18, col);
        c.drawPath(
            _sayBot
                ? polygon([r.topRight + const Offset(-40, 2), r.topRight + const Offset(-20, 2), r.topRight + const Offset(-22, -12)])
                : polygon([r.centerLeft + const Offset(4, -9), r.centerLeft + const Offset(4, 9), r.centerLeft + const Offset(-11, 0)]),
            fill(col));
        final w = textWidth(_say, 17);
        text(c, _say, Offset.zero, w > r.width - 24 ? 17 * (r.width - 24) / w : 17, Pal.ink);
      });
    }
    for (var i = 0; i < all.length; i++) {
      final k = appear(i, step: .03);
      if (k <= 0) continue;
      final win = _reveal && i == _secret;
      final p = g.ofIndex(i).center - Offset(0, win ? sin(time * 7).abs() * 8 : 0);
      final f = flip[i], sx = cos(f * pi).abs();
      at(c, p, k * (i == _sel || win ? 1.08 : 1), () {
        c.scale(max(.04, sx), 1);
        final w = g.cell - 6, r = Rect.fromCenter(center: Offset.zero, width: w, height: w);
        if (f > .5) {
          rr(c, r, w * .16, const Color(0xFF543083));
          text(c, '?', Offset.zero, w * .4, alpha(Colors.white, .18));
          return;
        }
        rr(c, r.translate(0, 3), w * .16, alpha(Pal.ink, .4));
        rr(c, r, w * .16, i == _sel || win ? Pal.sun : Colors.white);
        final q = Rect.fromLTRB(r.left + 3, r.top + 3, r.right - 3, r.bottom - w * .22);
        rr(c, q, w * .13, const Color(0xFFD8ECFF));
        c.save();
        c.clipRRect(RRect.fromRectAndRadius(q, Radius.circular(w * .13)));
        person(c, q.center + Offset(0, w * .05), w * .41, all[i], shirt: Pal.pieces[(i * 5 + 1) % 8]);
        c.restore();
        text(c, all[i].name, Offset(0, r.bottom - w * .115), w * .17, Pal.ink);
      });
    }
    for (final (i, r) in _btn.indexed) {
      final k = appear(i + 14, step: .03);
      if (k <= 0) continue;
      final a = _asked[i];
      at(c, r.center, k, () {
        final b = r.shift(-r.center);
        final col = a == null ? Pal.sun : (a ? Pal.mint : const Color(0xFF8A6BB5));
        if (a == null) rr(c, b.translate(0, 3), 13, shade(col, -.3));
        rr(c, b, 13, a == null && _busy ? shade(col, -.12) : col);
        final s = _questions[i].label, w = textWidth(s, 14);
        text(c, s, Offset.zero, min(14, 14 * (b.width - 10) / w), a == null ? Pal.ink : Colors.white);
        if (a == false) c.drawLine(Offset(b.left + 9, 0), Offset(b.right - 9, 0), stroke(alpha(Colors.white, .8), 1.6));
      });
    }
  }

  static const p1 = Pal.coral;
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .3;
  const f = [
    Face(name: '', hair: 1, skin: 0, long: true, glasses: true, hat: false, beard: false, earrings: false, bow: true),
    Face(name: '', hair: 0, skin: 3, long: false, glasses: false, hat: false, beard: true, earrings: false, bow: false),
    Face(name: '', hair: 2, skin: 1, long: true, glasses: false, hat: true, beard: false, earrings: true, bow: false),
    Face(name: '', hair: 4, skin: 1, long: false, glasses: true, hat: false, beard: true, earrings: false, bow: false),
    Face(name: '', hair: 0, skin: 2, long: true, glasses: false, hat: false, beard: false, earrings: true, bow: false),
    Face(name: '', hair: 3, skin: 0, long: false, glasses: false, hat: false, beard: false, earrings: false, bow: false),
  ];
  for (var i = 0; i < 9; i++) {
    final p = Offset(s.width / 2 + (i % 3 - 1) * u * 1.05, s.height / 2 + (i ~/ 3 - 1) * u * 1.05);
    final r = Rect.fromCenter(center: p, width: u, height: u);
    final down = i == 2 || i == 4 || i == 6;
    rr(c, r, u * .18, down ? const Color(0xFF6A3FA0) : Colors.white);
    if (down) {
      text(c, '?', p, u * .5, alpha(Colors.white, .5));
      continue;
    }
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(u * .18)));
    person(c, p + Offset(0, u * .05), u * .47, f[const [0, 1, 0, 2, 0, 3, 0, 4, 5][i]], shirt: Pal.pieces[i % 8]);
    c.restore();
  }
}
