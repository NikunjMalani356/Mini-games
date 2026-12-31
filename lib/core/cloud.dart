import 'package:brand_core/brand_core.dart'
    show AdPolicy, AdService, AnalyticsService, BannerSlot, ConsentService, LegalPage, RemoteConfigService, openLegalPage;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../firebase_options.dart';
import 'store.dart';

/// Firebase, Remote Config and ads. All of it comes from brand_core, the same
/// way as in Math Solitaire; the games themselves never touch this class.
///
/// Remote Config holds two JSON values: `data` (ads on or off and their ids,
/// terms, privacy) and `update_info` (when to ask for an update). Debug builds
/// always show Google's test ads.
class Cloud {
  static final _ads = AdService.instance;
  static final log = AnalyticsService.instance;

  /// True once ads can run on this phone and Remote Config has them on.
  static final adsOn = ValueNotifier(false);

  /// While the splash screen shows. Without it the games still work, only offline.
  static Future<void> init() => _ready ??= _init();
  static Future<void>? _ready;

  static Future<void> _init() async {
    Store.sessions++;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      log.enabled = true;
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
  }

  /// Once the menu is open: Remote Config, the privacy questions, then ads.
  /// Nothing waits for it.
  static Future<void> start() async {
    await _ready;
    await _ads.init(
      policy: const AdPolicy(),
      gatherConsent: ConsentService.instance.gather,
      onAdShown: log.adShown,
      onPaid: log.adPaid,
    );
    adsOn.value = _ads.supported && _ads.isAdsEnabled;
  }

  // ---- Between rounds ----

  static void roundFinished() {
    Store.rounds++;
    Store.roundsSinceAd++;
  }

  /// A full screen ad, if one is due: never in the first session, from the
  /// tenth finished round on, every third round and 150 seconds apart.
  static Future<void> betweenRounds() async {
    final due = _ads.shouldShowInterstitial(
        level: Store.rounds, levelsSince: Store.roundsSinceAd, removeAds: false, firstSession: Store.sessions <= 1);
    if (due && await _ads.showInterstitial('between_rounds')) Store.roundsSinceAd = 0;
  }

  // ---- Videos the player asks for ----

  static Listenable get videoChanged => _ads.rewardedLoaded;
  static bool get hasVideo => adsOn.value && _ads.rewardedLoaded.value;

  /// True when the player watched to the end.
  static Future<bool> watch(String placement) => _ads.showRewarded(placement);

  // ---- Links and updates ----

  static void openPrivacy() => openLegalPage(LegalPage.privacy);
  static void openTerms() => openLegalPage(LegalPage.terms);

  /// The page of this app in the store, where the player can rate it.
  static Future<void> rate() => _launch(defaultTargetPlatform == TargetPlatform.iOS
      ? 'https://apps.apple.com/app/id6854260766?action=write-review'
      : 'https://play.google.com/store/apps/details?id=com.vayro.minigames');

  /// Where the law asks for it, the player can change the ad choices later.
  static Future<bool> choicesNeeded() => ConsentService.instance.privacyOptionsRequired();
  static Future<void> showChoices() => ConsentService.instance.showPrivacyOptions();

  /// The update to offer now, or null.
  static Future<AppUpdate?> update() async {
    await _ready;
    await RemoteConfigService.instance.setUpRemoteConfig();
    final m = await RemoteConfigService.instance.getUpdateInfo();
    return m == null ? null : AppUpdate(m);
  }
}

class AppUpdate {
  AppUpdate(Map<String, dynamic> m)
      : title = _s(m, 'title', 'Update available'),
        message = _s(m, 'message', 'A new version is ready.'),
        news = _s(m, 'whats_new', ''),
        url = _s(m, 'play_store_url', _s(m, 'app_store_url', '')),
        force = m['update_type'] == 'force';
  final String title, message, news, url;

  /// The app cannot be used without this update.
  final bool force;

  static String _s(Map<String, dynamic> m, String key, String or) {
    final v = m[key]?.toString().trim() ?? '';
    return v.isEmpty ? or : v;
  }

  Future<void> open() => _launch(url);
}

Future<void> _launch(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Could not open $url: $e');
  }
}

/// The 320 x 50 banner under a screen. Takes no room while there is no ad.
class AdBar extends StatelessWidget {
  const AdBar({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => BannerSlot(color: color);
}
