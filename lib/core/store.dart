import 'package:shared_preferences/shared_preferences.dart';
import 'level.dart';

/// Saved progress and settings.
class Store {
  static SharedPreferences? _p;

  static Future<void> init() async {
    try {
      _p = await SharedPreferences.getInstance();
    } catch (_) {
      _p = null; // Play on without saving.
    }
  }

  static final _mem = <String, Object>{};
  static int _i(String k, int d) => (_mem[k] as int?) ?? _p?.getInt(k) ?? d;
  static bool _b(String k, bool d) => (_mem[k] as bool?) ?? _p?.getBool(k) ?? d;
  static void _set(String k, Object v) {
    _mem[k] = v;
    if (v is int) _p?.setInt(k, v);
    if (v is bool) _p?.setBool(k, v);
    if (v is String) _p?.setString(k, v);
  }

  static int level(String game, Difficulty d) => _i('lv_${game}_${d.name}', 1);
  static void setLevel(String game, Difficulty d, int v) => _set('lv_${game}_${d.name}', v);

  static int best(String game, Difficulty d) => _i('best_${game}_${d.name}', 0);
  static bool submitBest(String game, Difficulty d, int v) {
    if (v <= best(game, d)) return false;
    _set('best_${game}_${d.name}', v);
    return true;
  }

  /// Levels finished in one game across all modes.
  static int cleared(String game) => Difficulty.values.fold(0, (s, d) => s + level(game, d) - 1);

  /// Small choices inside a game, like the plane to fly with.
  static int pick(String what) => _i('pick_$what', 0);
  static void setPick(String what, int v) => _set('pick_$what', v);

  static int get coins => _i('coins', 60);
  static set coins(int v) => _set('coins', v < 0 ? 0 : v);

  /// Has the player seen the greeting and accepted the terms?
  static bool get welcomed => _b('welcomed', false);
  static set welcomed(bool v) => _set('welcomed', v);

  /// App starts, finished rounds of all games, and rounds since the last ad.
  static int get sessions => _i('sessions', 0);
  static set sessions(int v) => _set('sessions', v);
  static int get rounds => _i('rounds', 0);
  static set rounds(int v) => _set('rounds', v);
  static int get roundsSinceAd => _i('since_ad', 0);
  static set roundsSinceAd(int v) => _set('since_ad', v);

  /// Loudness of effects and music, 0 to 100.
  static int get volume => _i('volume', 100);
  static set volume(int v) => _set('volume', v.clamp(0, 100));
  static bool get sound => _b('sound', true);
  static set sound(bool v) => _set('sound', v);
  static bool get music => _b('music', true);
  static set music(bool v) => _set('music', v);
  static bool get haptic => _b('haptic', true);
  static set haptic(bool v) => _set('haptic', v);

  static String? get lastGame => (_mem['last'] as String?) ?? _p?.getString('last');
  static set lastGame(String? v) => _set('last', v ?? '');
  static Difficulty get lastDiff => Difficulty.values[_i('last_diff', 0).clamp(0, 3)];
  static set lastDiff(Difficulty d) => _set('last_diff', d.index);
}
