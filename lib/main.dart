import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/audio.dart';
import 'core/draw.dart';
import 'core/store.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Store.init();
  Sound.init(); // Loads in the background; the menu does not wait for it.
  runApp(const MiniGamesApp());
}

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
  void didChangeAppLifecycleState(AppLifecycleState state) => Sound.setPaused(state != AppLifecycleState.resumed);

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Mini Games',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'Montserrat',
          colorScheme: ColorScheme.fromSeed(seedColor: Pal.primary),
          scaffoldBackgroundColor: Pal.page,
        ),
        // Very large system fonts would break the boards, so growth is capped.
        builder: (_, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: child!),
        home: widget.home,
      );
}
