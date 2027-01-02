// Drives through every level of Wild Wheels with a simple robot and prints
// which seeds can be finished. Run with: dart run tool/check_wheels.dart
import 'dart:io';
import 'dart:math';
import 'package:mini_games/core/level.dart';
import 'package:mini_games/logic/wheels.dart';

/// Speed wanted in every 2 m of the track, and waiting times at some places.
class Plan {
  Plan(this.v, this.wait);
  final List<double> v;
  final Map<int, double> wait;
  Plan copy() => Plan([...v], {...wait});
}

const speeds = [1.5, 2.5, 3.5, 4.5, 6.0, 7.5, 10.0];

(bool, double, double, String) drive(int level, int mode, double t, int seed, Plan p) {
  final r = Ride(level, mode, t, seed);
  final left = {...p.wait};
  var best = 0.0, since = 0.0;
  const dt = 1 / 120;
  while (r.time < 60) {
    final cell = ((r.body.x + 4) / 2).floor().clamp(0, p.v.length - 1);
    final w = left[cell] ?? 0;
    var g = 0.0;
    if (r.grip == 0 && r.air > .06) {
      final lean = r.body.a + r.body.w * .25;
      g = lean > .12 ? 1 : (lean < -.12 ? -1 : 0);
    } else if (w > 0) {
      left[cell] = w - dt;
      g = r.speed > .2 ? -1 : (r.speed < -.2 ? 1 : 0);
    } else {
      final want = p.v[cell];
      g = r.speed < want ? 1 : (r.speed > want + 1.2 ? -1 : 0);
      if (r.body.a < -.95 && g > 0) g = 0;
    }
    r.gas = g;
    r.step(dt);
    if (r.state == RideState.won) return (true, r.finish, r.time, '');
    if (r.state == RideState.crashed) return (false, r.body.x, r.time, r.why);
    if (r.body.x > best + .3) {
      best = r.body.x;
      since = r.time;
    }
    if (r.time - since > 9) return (false, best, r.time, 'stuck');
  }
  return (false, best, r.time, 'time');
}

/// Looks for a way through: keeps the best plan and changes it where it failed.
(int, double, String) solve(int level, int mode, double t, int seed, int tries) {
  final rng = Random(level * 31 + mode);
  Plan? best;
  var far = -99.0;
  var why = '';
  for (var i = 0; i < tries; i++) {
    final Plan p;
    if (i < 5 || best == null) {
      p = Plan(List.filled(90, const [6.0, 4.5, 10.0, 7.5, 3.0][i % 5]), {});
    } else {
      p = best.copy();
      final at = ((far + 4) / 2).floor();
      for (var k = 0; k < 1 + rng.nextInt(3); k++) {
        final from = max(0, at - rng.nextInt(7)), v = speeds[rng.nextInt(speeds.length)];
        for (var c = from; c < min(90, from + 1 + rng.nextInt(6)); c++) p.v[c] = v;
      }
      if (rng.nextInt(3) == 0) p.wait[max(0, at - rng.nextInt(5))] = rng.nextDouble() * 6;
      if (rng.nextInt(4) == 0) p.wait.remove(p.wait.keys.isEmpty ? -1 : p.wait.keys.last);
    }
    final (won, x, time, s) = drive(level, mode, t, seed, p);
    if (won) return (i + 1, time, '');
    if (x > far - .2) {
      if (x > far) why = s;
      far = max(far, x);
      best = p;
    }
  }
  return (0, far, why);
}

void main(List<String> a) {
  final mode = int.parse(a[0]), from = int.parse(a[1]), to = int.parse(a[2]), tries = a.length > 3 ? int.parse(a[3]) : 60;
  for (var l = from; l <= to; l++) {
    final t = LevelSpec('wheels', Difficulty.values[mode], l).t;
    final log = <String>[];
    var done = false;
    // First the track that the game uses now, then all others.
    for (final salt in [int.parse(salts[mode][l - 1], radix: 36), for (var i = 0; i < 36; i++) i]) {
      if (done) break;
      final seed = wheelSeed(l, mode, salt), r = Ride(l, mode, t, seed);
      final (n, x, why) = solve(l, mode, t, seed, tries);
      if (n > 0) {
        stdout.writeln('OK $mode $l salt=$salt tries=$n time=${x.toStringAsFixed(1)} ${r.title} ${r.car.name} len=${r.finish.toStringAsFixed(0)} ${log.join(' ')}');
        done = true;
      } else {
        log.add('[$salt ${r.car.name} ${x.toStringAsFixed(1)}/${r.finish.toStringAsFixed(0)} $why]');
      }
    }
    if (!done) stdout.writeln('BAD $mode $l ${log.take(6).join(' ')}');
  }
}
