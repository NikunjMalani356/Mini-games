import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/audio.dart';
import 'core/draw.dart';
import 'core/fonts.dart';
import 'core/store.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await hideSystemBars();
  await Future.wait([Store.init(), Fonts.init()]);
  runApp(const MiniGamesApp(home: SplashScreen())); // Loads everything else.
}

/// Full screen: no status bar and no system navigation bar. A swipe from the
/// edge shows them for a moment, then they hide again by themselves.
Future<void> hideSystemBars() => SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

class MiniGamesApp extends StatefulWidget {
  const MiniGamesApp({super.key, this.home = const HomeScreen()});
  final Widget home;

  @override
  State<MiniGamesApp> createState() => _MiniGamesAppState();
}

class _MiniGamesAppState extends State<MiniGamesApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    Sound.setPaused(!active);
    if (active) hideSystemBars(); // Android brings the bars back after a pause.
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Mini Games',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: Fonts.family(FontWeight.w500),
          colorScheme: ColorScheme.fromSeed(seedColor: Pal.primary),
          scaffoldBackgroundColor: Pal.page,
        ),
        // Very large system fonts would break the boards, so growth is capped.
        builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          // While a swipe shows the bars, they stay see-through instead of black.
          value: SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
            systemNavigationBarContrastEnforced: false,
          ),
          child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child!),
        ),
        home: widget.home,
      );
}
