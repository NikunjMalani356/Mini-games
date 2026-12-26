import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'store.dart';

/// Every sound effect, named after its file in assets/sfx.
enum Sfx {
  tap, pop, place, slide, wrong, select, whoosh, flip, bounce, hit, pocket, splash, boom, kick, coin, star, hint,
  undo, clear, combo, win, goal, lose, start, hard, tick, paint, shatter,
  merge0, merge1, merge2, merge3, merge4, merge5, merge6, merge7, merge8, merge9;

  static Sfx merge(int step) => Sfx.values[Sfx.merge0.index + step.clamp(0, 9)];
}

/// Low latency effects plus one quiet music loop. Audio must never break a
/// game, so every failure in here is swallowed.
class Sound {
  static final _pools = <Sfx, AudioPool>{};
  static final _last = <Sfx, int>{};
  static AudioPlayer? _music;
  static bool _paused = false;

  static Future<void> init() async {
    try {
      await AudioPlayer.global
          .setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    } catch (_) {}
    for (final s in Sfx.values) {
      try {
        _pools[s] = await AudioPool.createFromAsset(path: 'sfx/${s.name}.wav', maxPlayers: s == Sfx.hit ? 4 : 2);
      } catch (_) {}
    }
    syncMusic();
  }

  static void play(Sfx s, {double volume = 1}) {
    if (!Store.sound || _paused) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_last[s] ?? 0) < 45) return;
    _last[s] = now;
    _pools[s]?.start(volume: volume.clamp(0.0, 1.0)).then((_) {}, onError: (_) {});
  }

  static Future<void> syncMusic() async {
    try {
      if (Store.music && !_paused) {
        final p = _music ??= AudioPlayer();
        await p.setReleaseMode(ReleaseMode.loop);
        await p.play(AssetSource('sfx/music.wav'), volume: .22);
      } else {
        await _music?.pause();
      }
    } catch (_) {}
  }

  /// Called when the app goes to or returns from the background.
  static void setPaused(bool v) {
    _paused = v;
    syncMusic();
  }

  static void buzz([int level = 0]) {
    if (!Store.haptic) return;
    switch (level) {
      case 0:
        HapticFeedback.selectionClick();
      case 1:
        HapticFeedback.lightImpact();
      default:
        HapticFeedback.heavyImpact();
    }
  }
}
