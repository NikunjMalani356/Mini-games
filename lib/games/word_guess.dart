import 'dart:math';
import 'package:flutter/material.dart';
import '../core/audio.dart';
import '../core/draw.dart';
import '../core/game.dart';
import '../logic/words.dart';

const wordDef = GameDef(
  id: 'word',
  title: 'Word Guess',
  color: Color(0xFF3FA66B),
  card: Color(0xFFFFECCE),
  ink: Color(0xFF424953),
  goal: 'Find the hidden five letter word',
  howTo: [
    'Type a five letter word and press Enter.',
    'Green letters are in the right place. Yellow letters are in the word, but somewhere else.',
    'Use the colors to find the word before the rows run out.',
  ],
  create: WordGame.new,
  thumb: _thumb,
);

const _green = Color(0xFF3FB56F), _yellow = Color(0xFFF2B632), _grey = Color(0xFF7C8791);

class WordGame extends MiniGame {
  late String secret;
  late int rows;
  final guesses = <String>[];
  final marks = <List<int>>[];
  final _at = <double>[];
  String _cur = '';
  double _shakeAt = -9, _typeAt = -9;
  final _known = <String, int>{};
  final _hinted = <int>{};
  late Grid g;
  final _keys = <(String, Rect)>[];

  @override
  Color get bg => const Color(0xFFF3F6EE);

  @override
  void start() {
    secret = Words.pick(rng, spec.t);
    rows = spec.t < .2 ? 7 : (spec.t > .9 ? 5 : 6);
  }

  @override
  void layout() {
    final kh = min(54.0, size.height * .088), kw = (size.width - 14) / 10;
    final top = size.height - kh * 3 - 4;
    g = Grid.fit(size, 5, rows, pad: 10, bottom: kh * 3 + 8, maxCell: 66);
    _keys.clear();
    for (final (r, row) in ['QWERTYUIOP', 'ASDFGHJKL', '>ZXCVBNM<'].indexed) {
      final w = [for (final ch in row.split('')) ch == '>' || ch == '<' ? kw * 1.5 : kw];
      var x = (size.width - w.fold(0.0, (a, b) => a + b)) / 2;
      for (final (i, ch) in row.split('').indexed) {
        _keys.add((ch, Rect.fromLTWH(x, top + r * kh, w[i], kh).deflate(2.2)));
        x += w[i];
      }
    }
  }

  @override
  void onDown(Offset p) {
    for (final (k, r) in _keys) if (r.inflate(2.5).contains(p)) return _key(k);
  }

  bool get _busy => _at.isNotEmpty && time - _at.last < 1.15;

  void _key(String k) {
    if (k == '<') {
      if (_cur.isEmpty) return;
      _cur = _cur.substring(0, _cur.length - 1);
      sfx(Sfx.undo, volume: .6);
    } else if (k == '>') {
      _enter();
    } else if (_cur.length < 5) {
      _cur += k;
      _typeAt = time;
      sfx(Sfx.tap);
    }
    buzz();
  }

  void _enter() {
    if (_busy) return;
    if (_cur.length < 5 || !Words.known(_cur)) {
      host.toast(_cur.length < 5 ? 'Five letters, please' : 'Not in the word list');
      sfx(Sfx.wrong);
      _shakeAt = time;
      return;
    }
    final m = Words.mark(_cur, secret), w = _cur;
    guesses.add(w);
    marks.add(m);
    _at.add(time);
    _cur = '';
    for (var i = 0; i < 5; i++) {
      after(.12 + i * .2, () => sfx(m[i] == 2 ? Sfx.merge(3 + i) : (m[i] == 1 ? Sfx.select : Sfx.flip)));
    }
    after(1.1, () {
      for (var i = 0; i < 5; i++) _known[w[i]] = max(_known[w[i]] ?? 0, m[i]);
      if (w == secret) {
        final left = rows - guesses.length;
        win(stars: left >= 2 ? 3 : left + 1, note: 'Found it in ${guesses.length}');
      } else if (guesses.length == rows) {
        after(.4, () => lose('The word was $secret'));
      }
    });
    wake(3);
  }

  @override
  bool hint() {
    if (_busy) return false;
    for (var i = 0; i < 5; i++) {
      if (_hinted.contains(i) || marks.any((m) => m[i] == 2)) continue;
      _hinted.add(i);
      _known[secret[i]] = max(_known[secret[i]] ?? 0, 1);
      fx.burst(g.center(i, guesses.length), _green, stars: true);
      return true;
    }
    if (_cur.isEmpty) {
      _cur = secret;
      _enter();
      return true;
    }
    return false;
  }

  @override
  List<Tool> tools() => [hintTool()];

  @override
  void paint(Canvas c) {
    final cell = g.cell;
    for (var r = 0; r < rows; r++) {
      for (var i = 0; i < 5; i++) {
        final k = appear(r * 2 + i, step: .03);
        if (k <= 0) continue;
        var p = g.center(i, r);
        var ch = '', col = Colors.white, ink = Pal.ink, sy = 1.0, sc = 1.0;
        var border = const Color(0xFFD5DCCB);
        if (r < guesses.length) {
          final f = clamp01((time - _at[r] - i * .2) / .3);
          sy = max(.04, cos(f * pi).abs());
          ch = guesses[r][i];
          if (f >= .5) {
            col = [_grey, _yellow, _green][marks[r][i]];
            border = col;
            ink = Colors.white;
          }
          if (over && guesses[r] == secret) p -= Offset(0, max(0, sin((time - _at[r]) * 7 - i * .7)) * 9);
        } else if (r == guesses.length && !over) {
          if (time - _shakeAt < .4) p += Offset(sin(time * 55) * 6, 0);
          if (i < _cur.length) {
            ch = _cur[i];
            border = const Color(0xFF9AA8A0);
            if (i == _cur.length - 1) sc = 1 + .16 * (1 - clamp01((time - _typeAt) / .14));
          } else if (_hinted.contains(i)) {
            ch = secret[i];
            ink = alpha(_green, .75);
            border = _green;
          }
        }
        at(c, p, k * sc, () {
          c.scale(1, sy);
          final b = Rect.fromCenter(center: Offset.zero, width: cell - 7, height: cell - 7);
          rr(c, b.translate(0, 2.5), cell * .17, shade(border, -.15));
          rr(c, b, cell * .17, border);
          rr(c, b.deflate(2.2), cell * .14, col);
          if (ch.isNotEmpty) text(c, ch, Offset.zero, cell * .55, ink);
        });
      }
    }
    for (final (i, (k, r)) in _keys.indexed) {
      final a = appear(i * .5 + 10, step: .025);
      if (a <= 0) continue;
      at(c, r.center, a, () {
        final b = r.shift(-r.center), m = _known[k];
        final full = _cur.length == 5;
        final col = k == '>'
            ? (full ? _green : const Color(0xFFC9D6C2))
            : m == null
                ? Colors.white
                : [const Color(0xFFA9B1B5), _yellow, _green][m];
        rr(c, b.translate(0, 2.5), 9, shade(col, -.18));
        rr(c, b, 9, col);
        final ink = m == null && k != '>' ? Pal.ink : Colors.white;
        if (k == '<') {
          c.drawPath(polygon([Offset(-b.width * .3, 0), Offset(-b.width * .12, -9), Offset(b.width * .28, -9), Offset(b.width * .28, 9), Offset(-b.width * .12, 9)]), fill(Pal.ink));
          cross(c, Offset(b.width * .08, 0), 3.6, Colors.white, 2);
        } else {
          text(c, k == '>' ? 'Enter' : k, Offset.zero, k == '>' ? 15 : 21, k == '>' && !full ? const Color(0xFF6E7C69) : ink);
        }
      });
    }
  }
}

void _thumb(Canvas c, Size s) {
  final u = s.width * .17, o = Offset(s.width / 2 - u * 2.5, s.height / 2 - u * 1.5);
  const w = ['BRAIN', 'GRAPE', 'GREAT'];
  const m = ['01000', '22201', '22222'];
  for (var r = 0; r < 3; r++) {
    for (var i = 0; i < 5; i++) {
      final b = Rect.fromLTWH(o.dx + i * u, o.dy + r * u, u, u).deflate(1.8);
      final k = int.parse(m[r][i]);
      rr(c, b, u * .18, r == 0 && k == 0 || k == 0 ? Colors.white : (k == 1 ? _yellow : const Color(0xFF1F7A49)));
      text(c, w[r][i], b.center, u * .62, k == 0 ? Pal.ink : Colors.white);
    }
  }
}
