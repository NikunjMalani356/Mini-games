import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'draw.dart';

/// Montserrat from the google_fonts package. The weights lie in assets/fonts,
/// where the package finds them by file name, so nothing is ever downloaded.
class Fonts {
  static const _weights = [FontWeight.w500, FontWeight.w700, FontWeight.w800, FontWeight.w900];
  static final _names = <FontWeight, String>{};

  /// The font of the name on the first screen: Lilita One.
  static String title = 'Lilita One';

  /// Changes whenever a font has arrived. Pictures listen to it, because only
  /// Text widgets refresh by themselves.
  static final changed = ValueNotifier(0);
  static int _arrived = 0;
  static final _all = Completer<void>();
  static Timer? _retry;

  /// Asks for all weights and waits a moment for them. Should one be late, the
  /// phone's own font is used until it arrives.
  static Future<void> init({Duration wait = const Duration(seconds: 3)}) {
    GoogleFonts.config.allowRuntimeFetching = false;
    PaintingBinding.instance.systemFonts.addListener(_onFont);
    _ask();
    _retry = Timer.periodic(const Duration(seconds: 15), (_) => _ask());
    return _all.future.timeout(wait, onTimeout: () {});
  }

  /// Weights that are already here or on their way are not asked for again.
  static void _ask() => runZonedGuarded(() {
        for (final w in _weights) _names[w] = GoogleFonts.montserrat(fontWeight: w).fontFamily!;
        title = GoogleFonts.lilitaOne().fontFamily!;
      }, (_, __) {}); // Not loaded: the timer tries again.

  static void _onFont() {
    clearTextCache();
    changed.value++;
    if (++_arrived < _weights.length + 1 || _all.isCompleted) return;
    _retry?.cancel();
    _all.complete();
  }

  /// The family that holds Montserrat in weight [w].
  static String family(FontWeight w) => _names[w] ?? 'Montserrat';
}
