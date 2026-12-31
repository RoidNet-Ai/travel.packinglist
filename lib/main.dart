import 'package:flutter/services.dart';

import 'package:flutter/foundation.dart' show kReleaseMode;

import 'dart:async';
import 'dart:convert';

import 'arabic_count.dart';
import 'core/type.dart';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' as intl;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_config.dart';
import 'packing.dart';
import 'templates.dart';
import 'travel_art.dart';
import 'ads/ads_init.dart';
import 'ads/banner_ad_bar.dart';
import 'ads/fullscreen_ads.dart';
import 'ads/native_ad_card.dart';
import 'ads/rewarded_ad.dart';
import 'upgrade/iap_config.dart';
import 'upgrade/pro_store.dart';
import 'upgrade/revenuecat_offers.dart';
import 'upgrade/upgrade_screen.dart';
import 'core/format.dart';

/// The policy pages the About dialog links to. One place, so the app and the
/// store listing cannot point at two different documents.
const policyPrivacyUrl =
    'https://roidnet.com/links/app-privacy.html?utm_source=travel.packinglist';
const policyTermsUrl =
    'https://roidnet.com/links/app-terms.html?utm_source=travel.packinglist';

/// Shown in Settings; kept in step with pubspec.yaml by a guard test.
const appVersionLabel = '1.0.3';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Capture builds only: the store set is taken in the language of the listing
  // it goes into. This app keeps its own Arabic switch, so the capture build
  // sets the same preference the reader would set in the app.
  if (const bool.fromEnvironment('CAPTURE_MODE') && !kReleaseMode) {
    const captureLocale = String.fromEnvironment(
      'CAPTURE_LOCALE',
      defaultValue: 'en',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('arabic', captureLocale == 'ar');
    // A trip, not a blank one: a frame may not say "Destination not set" over
    // an empty pass. This is the trip the walk then packs.
    if (prefs.getString('trip') == null) {
      final depart = DateTime.now().add(const Duration(days: 12));
      final arrival = depart.add(const Duration(days: 5));
      await prefs.setString(
        'trip',
        jsonEncode({
          'id': 'capture-trip',
          'type': 'city',
          'destination': 'Dubai',
          'depart': depart.toIso8601String(),
          'arrival': arrival.toIso8601String(),
          'adults': 2,
          'kids': 1,
          'conditions': <String>[],
          'outgoing': <String>[],
          'returning': <String>[],
          'extras': ['Phone charger', 'Sunscreen', 'Snacks for the flight'],
          'removed': <String>[],
          'qty': <String, int>{},
          'perDay': <String>[],
          'onceOnly': <String>[],
          'renamed': <String, String>{},
          'pinned': <String>[],
        }),
      );
    }
  }
  // Consent and the ads SDK run beside the first frame, never in front of it.
  // start() does not throw: a build that cannot initialise ads runs with them
  // off instead of taking the app down.
  unawaited(AdsInit.start());
  // The store is read beside the first frame: a slow or missing store never
  // holds the list back, and the app simply stays on the free templates.
  unawaited(ProStore.instance.start());
  runApp(
    PackingApp(
      model: Packing(await SharedPreferences.getInstance()),
      storeOffers: const RevenueCatOffers(),
    ),
  );
}

/// The status bar follows the surface under it. Flutter estimates the bar
/// brightness from the AppBar colour and can draw white icons on the cream
/// bar, so the icon brightness is pinned to the real background instead.
SystemUiOverlayStyle packingOverlay(Color surface) {
  final dark = surface.computeLuminance() < 0.5;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: surface,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
  );
}

ThemeData packingTheme({required bool ar, bool dark = false}) {
  final base = ThemeData(
    colorSchemeSeed: const Color(0xFF075864),
    fontFamily: ar ? "Almarai" : "Noto Sans",
    fontFamilyFallback: const ["Almarai", "Noto Sans"],
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: dark ? null : const Color(0xFFEAF6FC),
  );
  final surface = base.scaffoldBackgroundColor;
  final text = base.textTheme;
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      systemOverlayStyle: packingOverlay(surface),
      titleTextStyle: text.titleLarge?.copyWith(
        fontSize: 23,
        fontWeight: FontWeight.w800,
        color: base.colorScheme.onSurface,
      ),
    ),
    // One step per screen, read at arm's length: large bold type and one
    // big primary action, the same on every screen.
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontSize: 29,
        fontWeight: FontWeight.w800,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w800,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
      titleSmall: text.titleSmall?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: text.bodyLarge?.copyWith(fontSize: 17, height: 1.35),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 16, height: 1.35),
      labelLarge: text.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: packingButtonLabel(ar, 18, FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: packingButtonLabel(ar, 17, FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: base.colorScheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      labelTextStyle: WidgetStatePropertyAll(
        text.labelMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// A percent sign and its number are a bidi pair, so the pair is isolated
/// left to right and a thin space keeps the Arabic-Indic zero clear of the
/// sign's own dots: at small sizes a bare zero is a lone dot that reads as a
/// printing mark rather than as a number.
String pctLabel(int n, {required bool ar}) =>
    ar ? '\u2066٪\u2009${arabicDigits(n)}\u2069' : '\u2066$n%\u2069';

/// Latin digits in every language (Muhammad, 2026-12-15).
String arabicDigits(int n) => '$n';

/// intl hands out the digits and the month name together: every ar locale
/// canonicalises to Arabic-Indic digits, so pinning a formatter to 'en' to
/// keep the digits Latin pins the month name to English as well. That is how
/// the picker said "Dec" while the trip labels said "ديسمبر". This formats in
/// Arabic and maps the digits back to Latin, so both are right at once.
const _arabicIndicDigits =
    '\u0660\u0661\u0662\u0663\u0664\u0665\u0666\u0667\u0668\u0669';
const _latinDigits = '0123456789';

/// The same text with every Arabic-Indic digit replaced by its Latin one.
String latinizeDigits(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final i = _arabicIndicDigits.indexOf(String.fromCharCode(rune));
    buffer.write(i < 0 ? String.fromCharCode(rune) : _latinDigits[i]);
  }
  return buffer.toString();
}

/// A DateFormat that formats in [locale] and returns Latin digits.
///
/// This is the only place in lib/ that may construct a date formatter, so
/// there is one place to audit instead of one per call site.
class LatinDateFormat extends intl.DateFormat {
  LatinDateFormat(super.pattern, [super.locale = 'ar']);

  @override
  String format(DateTime date) => latinizeDigits(super.format(date));
}

/// A trip date with Latin digits in both languages. The Material
/// localizations medium-date formatter in Arabic renders Arabic-Indic
/// digits (store frames ar-01/ar-06/ar-07, 2026-12-22), so dates are formatted
/// here instead: Arabic month names, Latin day and year.
const arabicMonthNames = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

const englishMonthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String tripDateLabel(DateTime date, {required bool ar}) => ar
    ? '${date.day} ${arabicMonthNames[date.month - 1]} ${date.year}'
    : '${englishMonthNames[date.month - 1]} ${date.day}, ${date.year}';

/// Arabic material strings with Latin digits. The stock Arabic
/// localizations format dates and numbers with Arabic-Indic digits, and
/// every ar locale canonicalises to that, so the date picker header
/// showed them even with an ar_MA locale (2026-12-22). This subclass
/// keeps the Arabic strings and weekday letters, and formats every
/// number-bearing string with Latin digits.
class _LatinDigitsMaterialLocalizationsAr extends MaterialLocalizationAr {
  _LatinDigitsMaterialLocalizationsAr()
    : super(
        // Arabic names and Latin digits, not English names and Latin
        // digits: LatinDateFormat formats in Arabic and converts the digits.
        fullYearFormat: LatinDateFormat('y'),
        compactDateFormat: LatinDateFormat('d/M/y'),
        shortDateFormat: LatinDateFormat('d/M/y'),
        mediumDateFormat: LatinDateFormat('d MMM y'),
        // Weekday letters and first day of week stay Arabic, from ar_EG.
        longDateFormat: LatinDateFormat('EEEE', 'ar_EG'),
        yearMonthFormat: LatinDateFormat('MMMM y'),
        shortMonthDayFormat: LatinDateFormat('d MMM'),
        decimalFormat: decimalPatternFormat('en'),
        twoDigitZeroPaddedFormat: twoDigitZeroPaddedFormat(),
      );

  static const _weekdaysAr = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  @override
  String formatMediumDate(DateTime date) => tripDateLabel(date, ar: true);

  @override
  String formatFullDate(DateTime date) =>
      '${_weekdaysAr[date.weekday - 1]}، ${tripDateLabel(date, ar: true)}';

  @override
  String formatMonthYear(DateTime date) =>
      '${arabicMonthNames[date.month - 1]} ${date.year}';

  @override
  String formatShortMonthDay(DateTime date) =>
      '${date.day} ${arabicMonthNames[date.month - 1]}';
}

class _LatinDigitsMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _LatinDigitsMaterialDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<MaterialLocalizations> load(Locale locale) async {
    // The stock delegate initialises intl locale data; constructing
    // DateFormats before that throws LocaleDataException.
    await GlobalMaterialLocalizations.delegate.load(locale);
    return _LatinDigitsMaterialLocalizationsAr();
  }

  @override
  bool shouldReload(_LatinDigitsMaterialDelegate old) => false;
}

class PackingApp extends StatefulWidget {
  const PackingApp({
    super.key,
    required this.model,
    this.storeOffers = const NoStoreOffers(),
    this.rewardedShow,
  });
  final Packing model;
  final StoreOffers storeOffers;

  /// Test seam for the rewarded ad; null runs the real AdMob unit.
  final Future<bool> Function()? rewardedShow;

  @override
  State<PackingApp> createState() => _PackingAppState();
}

class _PackingAppState extends State<PackingApp> {
  late bool ar = widget.model.prefs.getBool('arabic') ?? false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: Locale(ar ? 'ar' : 'en'),
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      _LatinDigitsMaterialDelegate(),
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: packingTheme(ar: ar),
    darkTheme: packingTheme(ar: ar, dark: true),
    home: PackingHome(
      model: widget.model,
      ar: ar,
      storeOffers: widget.storeOffers,
      rewardedShow: widget.rewardedShow,
      changeLanguage: () async {
        setState(() => ar = !ar);
        await widget.model.prefs.setBool('arabic', ar);
      },
    ),
  );
}

class PackingHome extends StatefulWidget {
  const PackingHome({
    super.key,
    required this.model,
    required this.ar,
    required this.changeLanguage,
    required this.storeOffers,
    this.rewardedShow,
  });
  final Packing model;
  final bool ar;
  final VoidCallback changeLanguage;
  final StoreOffers storeOffers;
  final Future<bool> Function()? rewardedShow;
  @override
  State<PackingHome> createState() => _PackingHomeState();
}

class _PackingHomeState extends State<PackingHome> {
  late final upgrade = UpgradePrompt(
    widget.storeOffers,
    isPro: () => ProStore.instance.pro,
  );
  Packing get model => widget.model;
  String txt(String en, String ar) => widget.ar ? ar : en;
  late int stage = model.trip == null ? 0 : 4;
  Trip? selected;
  int adults = 1, kids = 0;
  final conditions = <Condition>{};
  bool back = false, byBag = true, finishing = false;

  /// Templates unlocked by watching a rewarded ad, kept on this device.
  Set<String> get rewardedTemplates =>
      (model.prefs.getStringList('rewarded_templates') ?? const []).toSet();

  /// The free templates in [IapConfig.freeTemplates] (35% of the eight,
  /// rounded up) stay free so the app is useful before anyone pays; the
  /// rest are the paid tier, one rewarded ad unlocks one more, and a
  /// purchase unlocks all. Fail-closed: no proven purchase, no unlock.
  bool tripUnlocked(int index) =>
      index < IapConfig.freeTemplates ||
      ProStore.instance.pro ||
      rewardedTemplates.contains(Trip.values[index].name);

  int get freeCount =>
      Trip.values.indexed.where((e) => tripUnlocked(e.$1)).length;

  bool rewardedBusy = false;
  String? rewardedMessage;
  bool rewardedFailed = false;

  Trip? get firstLocked {
    for (final (i, trip) in Trip.values.indexed) {
      if (!tripUnlocked(i)) return trip;
    }
    return null;
  }

  int get lockedCount => Trip.values.length - freeCount;

  /// Watch one rewarded video, open one locked template, keep it open on
  /// this device. Every failure path unlocks nothing (fail-closed).
  Future<bool> unlockWithReward(Trip trip) async {
    final earned = await (widget.rewardedShow ?? RewardedAdService.show)();
    if (!earned) return false;
    final next = rewardedTemplates..add(trip.name);
    await model.prefs.setStringList('rewarded_templates', next.toList());
    return true;
  }

  /// The visible rewarded entry: home, templates and the locked cards all
  /// land here, before the free templates run out, with loading and
  /// failure said out loud instead of a silent nothing.
  Future<void> watchRewarded([Trip? trip]) async {
    final target = trip ?? firstLocked;
    if (target == null || rewardedBusy) return;
    setState(() {
      rewardedBusy = true;
      rewardedMessage = null;
      rewardedFailed = false;
    });
    final earned = await unlockWithReward(target);
    if (!mounted) return;
    setState(() {
      rewardedBusy = false;
      rewardedFailed = !earned;
      rewardedMessage = earned
          ? txt(
              '${local(tripLabels[target]!, false)} is open now.',
              'فُتح قالب «${local(tripLabels[target]!, true)}» الآن.',
            )
          : txt(
              'The video did not finish, so nothing opened. Try again.',
              'لم يكتمل الفيديو، فلم يُفتح شيء. حاول مجددًا.',
            );
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(rewardedMessage!)));
  }

  Future<void> openPaidTier(Trip trip) async {
    await upgrade.openLockedFeature(
      context,
      ar: widget.ar,
      onRewardedUnlock: () => unlockWithReward(trip),
    );
    if (mounted) setState(() {});
  }

  /// The rewarded card, shown wherever templates are chosen or counted:
  /// one clear button, its loading state, and its result underneath.
  Widget rewardedCard() {
    final theme = Theme.of(context);
    if (ProStore.instance.pro || lockedCount == 0) {
      return const SizedBox.shrink();
    }
    return Column(
      key: const ValueKey('rewarded-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('rewarded-button'),
          onPressed: rewardedBusy ? null : () => watchRewarded(),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(60),
            textStyle: packingButtonLabel(widget.ar, 18, FontWeight.w800),
          ),
          icon: rewardedBusy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const Icon(Icons.play_circle_outline, size: 28),
          label: Text(
            rewardedBusy
                ? txt('Loading ad...', 'جارٍ تحميل الإعلان...')
                : txt(
                    'Watch a video, unlock a template',
                    'شاهد فيديو وافتح قالبًا',
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          txt(
            'One video opens one of the $lockedCount locked templates, '
                'and it stays open.',
            'فيديو واحد يفتح قالبًا من القوالب المقفلة '
                '(${number(lockedCount)}) ويبقى مفتوحًا.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, height: 1.3),
        ),
        if (rewardedMessage != null) ...[
          const SizedBox(height: 6),
          Text(
            rewardedMessage!,
            key: const ValueKey('rewarded-message'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: rewardedFailed
                  ? theme.colorScheme.error
                  : theme.colorScheme.primary,
            ),
          ),
        ],
      ],
    );
  }

  bool searching = false, hidePacked = false;

  /// Items ticked since entering the checklist; leaving after real work
  /// is a natural break where a capped interstitial may show.
  int checksThisVisit = 0;

  late final AdsLifecycleObserver _adsLifecycle = AdsLifecycleObserver(
    onboardingDone: () => model.trip != null,
  );

  @override
  void initState() {
    super.initState();
    _adsLifecycle.attach();
    // Preload the full-screen formats beside the first frame; each waits
    // for consent/SDK readiness itself and stays silent if ads are off.
    FullScreenAds.preloadAll();
  }

  @override
  void dispose() {
    _adsLifecycle.detach();
    super.dispose();
  }

  /// A natural break: capped interstitial, never over the paywall (this
  /// is only called from list/trip transitions), never for Pro.
  void naturalBreak(String reason) {
    if (ProStore.instance.pro) return;
    unawaited(FullScreenAds.maybeShowInterstitial(reason));
  }

  Bag? bagFilter;
  String query = '';

  @override
  Widget build(BuildContext context) {
    final screen = [
      txt('What kind of trip?', 'ما نوع الرحلة؟'),
      txt('Who is going?', 'من سيسافر؟'),
      txt('What should we plan for?', 'ما ظروف الرحلة؟'),
      txt('My list', 'قائمتي'),
      txt('Trip pass', 'بطاقة الرحلة'),
      txt('My trips', 'رحلاتي'),
      txt('Settings', 'الإعدادات'),
    ][stage];
    return Scaffold(
      // The banner sits directly ABOVE the bottom navigation bar on every
      // screen, never under or behind it and never over a button. It
      // collapses to nothing until an ad has loaded, so a build with ads
      // off, unfilled or unconfigured leaves no empty box behind.
      bottomNavigationBar: ListenableBuilder(
        listenable: ProStore.instance,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!ProStore.instance.pro)
              const BannerAdBar(key: ValueKey('banner-ad')),
            NavigationBar(
              key: const ValueKey('main-nav'),
              selectedIndex: navIndex,
              onDestinationSelected: goNav,
              destinations: [
                NavigationDestination(
                  key: const ValueKey('nav-home'),
                  icon: const Icon(Icons.luggage_outlined),
                  selectedIcon: const Icon(Icons.luggage),
                  label: txt('Home', 'الرئيسية'),
                ),
                NavigationDestination(
                  key: const ValueKey('nav-templates'),
                  icon: const Icon(Icons.grid_view_outlined),
                  selectedIcon: const Icon(Icons.grid_view),
                  label: txt('Templates', 'القوالب'),
                ),
                NavigationDestination(
                  key: const ValueKey('nav-trips'),
                  icon: const Icon(Icons.card_travel_outlined),
                  selectedIcon: const Icon(Icons.card_travel),
                  label: txt('My trips', 'رحلاتي'),
                ),
                NavigationDestination(
                  key: const ValueKey('nav-settings'),
                  icon: const Icon(Icons.settings_outlined),
                  selectedIcon: const Icon(Icons.settings),
                  label: txt('Settings', 'الإعدادات'),
                ),
              ],
            ),
          ],
        ),
      ),
      appBar: AppBar(
        title: Text(screen),
        leading: stage == 3 || stage == 5
            ? BackButton(
                onPressed: () {
                  final worked = stage == 3 && checksThisVisit >= 3;
                  setState(() => stage = 4);
                  if (worked) naturalBreak('left-checklist');
                },
              )
            : stage > 0 && stage < 3
            ? BackButton(onPressed: () => setState(() => stage--))
            : null,
        actions: [
          // Same weight as the icons beside it: a text button between two
          // icon buttons read as a label, not as a control.
          IconButton(
            icon: const Icon(Icons.translate),
            tooltip: txt('Language', 'اللغة'),
            onPressed: widget.changeLanguage,
          ),
          if (stage == 3)
            IconButton(
              icon: Icon(searching ? Icons.search_off : Icons.search),
              tooltip: txt('Find an item', 'ابحث عن غرض'),
              onPressed: () => setState(() {
                searching = !searching;
                if (!searching) query = '';
              }),
            ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: txt('About', 'حول التطبيق'),
            onPressed: about,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (stage <= 4) stepHeader(),
            Expanded(
              // A light fade/slide between steps: lively, but the step
              // itself stays one screen with one big action.
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOut,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.04, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey('stage-$stage'),
                  child: switch (stage) {
                    0 => tripChoice(),
                    1 => travellers(),
                    2 => options(),
                    3 => checklist(),
                    5 => tripsScreen(),
                    6 => settingsScreen(),
                    _ => ticket(),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  int get navIndex => switch (stage) {
    3 || 4 => 0,
    5 => 2,
    6 => 3,
    _ => 1,
  };

  void goNav(int index) => setState(() {
    stage = switch (index) {
      0 => model.trip == null ? 0 : 4,
      2 => 5,
      3 => 6,
      _ => 0,
    };
  });

  /// Which of the three steps this screen is: choose the trip, review the
  /// items, pack the bag. One step per screen, said at the top of each.
  int get stepNumber => switch (stage) {
    0 => 1,
    1 || 2 => 2,
    _ => 3,
  };

  Widget stepHeader() {
    final theme = Theme.of(context);
    final labels = [
      txt('Choose the trip', 'اختر الرحلة'),
      txt('Review the items', 'راجع العناصر'),
      txt('Pack the bag', 'جهّز الحقيبة'),
    ];
    final current = stepNumber;
    return Semantics(
      key: const ValueKey('step-indicator'),
      label: txt('Step $current of 3', 'الخطوة ${number(current)} من 3'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Column(
          children: [
            Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0)
                    Container(
                      width: 28,
                      height: 3,
                      margin: const EdgeInsets.only(bottom: 22),
                      color: i < current
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                    ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: i < current
                              ? theme.colorScheme.primary
                              : theme.colorScheme.surfaceContainerHighest,
                          foregroundColor: i < current
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurfaceVariant,
                          child: i + 1 < current
                              ? const Icon(Icons.check, size: 19)
                              : Text(
                                  number(i + 1),
                                  textDirection: widget.ar
                                      ? TextDirection.rtl
                                      : TextDirection.ltr,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          labels[i],
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: i + 1 == current
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: i + 1 == current
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget tripChoice() {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // The suitcase identity: a painted sky with plane, dotted route
        // and suitcases behind the one thing to do on this screen.
        TravelHero(
          key: const ValueKey('home-hero'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  txt('Pack your bag, step by step', 'جهّز حقيبتك خطوة بخطوة'),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  txt(
                    'Pick your trip. We build the list.',
                    'اختر رحلتك، ونجهّز لك القائمة.',
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    color: Color(0xFFD9F2FA),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (model.trip != null) ...[
          FilledButton.icon(
            key: const ValueKey('resume-trip'),
            onPressed: () => setState(() => stage = 4),
            icon: const Icon(Icons.inventory_2_outlined, size: 26),
            label: Text(txt('Resume current list', 'متابعة القائمة الحالية')),
          ),
          const SizedBox(height: 14),
        ],
        // The free/locked counter, said plainly before any lock is met.
        Row(
          children: [
            Icon(
              Icons.lock_open_outlined,
              size: 24,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                txt(
                  '$freeCount of ${Trip.values.length} templates free, '
                      '$lockedCount locked',
                  'قوالب مجانية: ${number(freeCount)} من '
                      '${number(Trip.values.length)}'
                      '، ومقفلة: ${number(lockedCount)}',
                ),
                key: const ValueKey('free-counter'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        rewardedCard(),
        const SizedBox(height: 12),
        for (final (i, trip) in Trip.values.indexed) ...[
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              key: ValueKey('template-${trip.name}'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: CircleAvatar(
                radius: 25,
                backgroundColor: tripUnlocked(i)
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                foregroundColor: tripUnlocked(i)
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                child: Icon(
                  [
                    Icons.location_city,
                    Icons.beach_access_outlined,
                    Icons.ac_unit,
                    Icons.home_outlined,
                    Icons.groups_outlined,
                    Icons.luggage_outlined,
                    Icons.forest_outlined,
                    Icons.work_outline,
                  ][i],
                  size: 28,
                ),
              ),
              title: Text(
                local(tripLabels[trip]!, widget.ar),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                tripUnlocked(i)
                    ? txt('Free · tap to start', 'مجاني · اضغط للبدء')
                    : txt(
                        'Locked · video or Plus opens it',
                        'مقفل · يفتحه فيديو أو بلس',
                      ),
                style: const TextStyle(fontSize: 15),
              ),
              trailing: Icon(
                tripUnlocked(i) ? Icons.chevron_right : Icons.lock_outline,
                size: 28,
              ),
              onTap: () async {
                if (!tripUnlocked(i)) {
                  await openPaidTier(trip);
                  return;
                }
                setState(() {
                  selected = trip;
                  stage = 1;
                });
              },
            ),
          ),
          // One labelled native ad inside the list, clear of the cards;
          // collapses to nothing until loaded, gone for Pro.
          if (i == 3) NativeAdCard(label: txt('Ad', 'إعلان')),
        ],
      ],
    );
  }

  Widget travellers() => step(
    [
      Text(
        txt(
          'Step 2: who is travelling? Each person gets their own section.',
          'الخطوة الثانية: من سيسافر؟ لكل مسافر قسمه الخاص.',
        ),
        style: const TextStyle(fontSize: 18, height: 1.35),
      ),
      const SizedBox(height: 8),
      counter(
        txt('Adults', 'البالغون'),
        adults,
        (v) => setState(() => adults = v),
        1,
      ),
      counter(
        txt('Children', 'الأطفال'),
        kids,
        (v) => setState(() => kids = v),
        0,
      ),
    ],
    txt('Next', 'التالي'),
    () => setState(() => stage = 2),
  );

  Widget counter(String title, int n, ValueChanged<int> set, int min) => Card(
    child: ListTile(
      title: Text(
        title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: n > min ? () => set(n - 1) : null,
            tooltip: txt('Remove one', 'أنقص واحدًا'),
            icon: const Icon(Icons.remove),
          ),
          countPill(n),
          IconButton(
            onPressed: n < 8 ? () => set(n + 1) : null,
            tooltip: txt('Add one', 'أضف واحدًا'),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    ),
  );

  Widget options() => step(
    [
      Text(
        txt(
          'Step 2: choose only what applies to this trip.',
          'الخطوة الثانية: اختر ما ينطبق على هذه الرحلة فقط.',
        ),
        style: const TextStyle(fontSize: 18, height: 1.35),
      ),
      const SizedBox(height: 8),
      for (final (i, option) in Condition.values.indexed)
        CheckboxListTile(
          title: Text(
            local(
              const [
                ('Rain expected', 'أتوقع المطر'),
                ('Hot days', 'أيام حارة'),
                ('Doing laundry', 'سأغسل الملابس'),
              ][i],
              widget.ar,
            ),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          value: conditions.contains(option),
          onChanged: (v) => setState(
            () => v! ? conditions.add(option) : conditions.remove(option),
          ),
        ),
      if (model.trip != null)
        Text(
          txt(
            'Starting a new trip replaces the current checklist. Next-trip notes stay.',
            'القائمة الجديدة تستبدل القائمة الحالية. تبقى ملاحظات الرحلة المقبلة.',
          ),
        ),
    ],
    txt('Make my list', 'جهّز قائمتي'),
    () async {
      if (finishing) return;
      finishing = true;
      final first = model.trip == null;
      await model.start(selected!, adults, kids, conditions);
      if (!mounted) return;
      if (first) await upgrade.finishOnboarding(context, ar: widget.ar);
      if (mounted) {
        setState(() {
          finishing = false;
          stage = 4;
          back = false;
          byBag = true;
        });
      }
    },
  );

  Widget step(List<Widget> content, String label, VoidCallback next) => Column(
    children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(16), children: content),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const ValueKey('step-next'),
            onPressed: next,
            child: Text(label),
          ),
        ),
      ),
    ],
  );

  String dateLabel(DateTime? date) => date == null
      ? txt('Not set', 'غير محدد')
      : tripDateLabel(date, ar: widget.ar);

  Future<void> editDate(bool returning) async {
    final now = DateUtils.dateOnly(DateTime.now());
    final earliest = returning
        ? model.depart ?? DateTime(now.year - 10)
        : DateTime(now.year - 10);
    final initial = (returning ? model.arrival : model.depart) ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(earliest) ? earliest : initial,
      firstDate: earliest,
      lastDate: DateTime(now.year + 10),
    );
    if (!mounted || date == null) return;
    setState(() {
      if (returning) {
        model.arrival = date;
      } else {
        model.depart = date;
        if (model.arrival?.isBefore(date) ?? false) model.arrival = null;
      }
    });
    await model.save();
  }

  Future<void> editDestination() async {
    var draft = model.destination;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(txt('Destination', 'الوجهة')),
        content: TextFormField(
          initialValue: draft,
          maxLength: 60,
          onChanged: (s) => draft = s,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(txt('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft.trim()),
            child: Text(txt('Save', 'حفظ')),
          ),
        ],
      ),
    );
    if (!mounted || value == null) return;
    setState(() => model.destination = value);
    await model.save();
  }

  String pct(int n) => pctLabel(n, ar: widget.ar);

  String number(int n) => widget.ar ? arabicDigits(n) : '$n';

  Widget ticket() {
    final total = model.items(returning: false).length;
    final percent = total == 0
        ? 0
        : (100 * model.outgoing.length / total).round();
    final theme = Theme.of(context);
    void list(bool returning) => setState(() {
      back = returning;
      stage = 3;
      bagFilter = null;
      checksThisVisit = 0;
    });
    // A short screen: build it whole so every action is reachable by
    // semantics and finders without a scroll first.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            txt('PACKING PASS', 'بطاقة تجهيز السفر'),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          TravelHero(
            key: const ValueKey('trip-pass-card'),
            compact: true,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.flight_takeoff,
                        color: Color(0xFFB8E4F9),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          local(tripLabels[model.trip]!, widget.ar),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: const Color(0xFFB8E4F9),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    model.destination.isEmpty
                        ? txt('Destination not set', 'الوجهة غير محددة')
                        : model.destination,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      height: 1.18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed: editDestination,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFCDEFFF),
                    ),
                    child: Text(txt('Edit destination', 'تعديل الوجهة')),
                  ),
                  // A reviewer of a competitor could not find where to change
                  // the dates short of rebuilding the trip, so both legs say
                  // they are editable and the whole row opens the picker.
                  _DateRow(
                    icon: Icons.flight_takeoff,
                    label: txt('Departure', 'الذهاب'),
                    value: dateLabel(model.depart),
                    editHint: txt('Change', 'تعديل'),
                    onTap: () => editDate(false),
                  ),
                  const SizedBox(height: 8),
                  // A percent sign and its number are a bidi pair, and the pair
                  // has to come out as the number then the sign when read right
                  // to left: "0٪". Isolating it left to right with the sign
                  // first puts the sign on the left of the number on screen.
                  Text(
                    widget.ar ? '${pct(percent)} جاهزة' : '$percent% packed',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: total == 0 ? 0 : model.outgoing.length / total,
                    color: const Color(0xFFB8E4F9),
                    backgroundColor: const Color(0xFF377884),
                    minHeight: 6,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tripLine(),
                    style: const TextStyle(color: Color(0xFFB8E4F9)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => list(false),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFCDEFFF),
                        foregroundColor: const Color(0xFF064856),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      child: Text(
                        txt('Open departure list', 'افتح قائمة الذهاب'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, size) => Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < (size.maxWidth / 12).floor(); i++)
                  Container(
                    width: 6,
                    height: 1,
                    color: theme.colorScheme.outline,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _DateRow(
            icon: Icons.flight_land,
            label: txt('Return leg', 'رحلة العودة'),
            value: dateLabel(model.arrival),
            editHint: txt('Change', 'تعديل'),
            onTap: () => editDate(true),
            dark: false,
          ),
          const SizedBox(height: 12),
          bagSummary(),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => list(true),
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: Text(txt('Open return list', 'افتح قائمة العودة')),
          ),
          const SizedBox(height: 12),
          rewardedCard(),
          // My trips lives in the bottom bar now; only starting over stays.
          Center(
            child: TextButton(
              onPressed: () {
                setState(() {
                  selected = null;
                  stage = 0;
                });
                naturalBreak('new-trip');
              },
              child: Text(txt('New trip', 'رحلة جديدة')),
            ),
          ),
        ],
      ),
    );
  }

  String packedLabel(int checked, int total) => txt(
    '$checked of $total packed',
    'تم تجهيز ${number(checked)} من أصل ${number(total)}',
  );

  Widget tripsScreen() {
    final trips = model.trips;
    // The list keeps the top and the action keeps the bottom. With one trip
    // that used to leave two thirds of the screen blank under the button,
    // which read as a screen that had not finished loading.
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            children: [
              if (trips.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    txt(
                      'No trips saved yet. Every trip you make stays here.',
                      'لا رحلات محفوظة بعد. كل رحلة تجهزها تبقى هنا.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final t in trips)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding: const EdgeInsetsDirectional.only(
                      start: 16,
                      end: 4,
                    ),
                    title: Text(
                      t.destination.isEmpty
                          ? local(tripLabels[t.trip]!, widget.ar)
                          : t.destination,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.ar
                              ? '${dateLabel(t.depart)}، ${packedLabel(t.checked, t.total)}'
                              : '${dateLabel(t.depart)} · ${packedLabel(t.checked, t.total)}',
                          // Starts with a Latin digit in Arabic too, so the
                          // direction is stated, not resolved by bidi.
                          textDirection: widget.ar
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                        ),
                        const SizedBox(height: 6),
                        // How far this trip has got, as a bar. The line above says
                        // it in words, but a bar is what the eye reads at a glance
                        // when you are choosing which trip to open.
                        LayoutBuilder(
                          builder: (context, box) {
                            final fraction = t.total == 0
                                ? 0.0
                                : t.checked / t.total;
                            // A three-percent fill is a sliver, and a square
                            // sliver in a rounded track reads as a glitch. The
                            // fill keeps a rounded end and a minimum width, so
                            // even the first item looks like a bar that began.
                            final width = fraction <= 0
                                ? 0.0
                                : (box.maxWidth * fraction).clamp(
                                    10.0,
                                    box.maxWidth,
                                  );
                            return Container(
                              key: ValueKey('trip-progress-${t.id}'),
                              height: 7,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                // A pale line under a line of text reads as a
                                // divider. The track is dark enough and
                                // outlined, so it reads as a bar at zero too.
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                              ),
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Container(
                                  key: ValueKey('trip-progress-fill-${t.id}'),
                                  width: width,
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (t.bags.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          // What is left, not only how much is done: a person
                          // opening this screen is choosing which bag to pack
                          // next. Three rows is the card's limit; the trip
                          // itself holds the rest.
                          for (final bag in t.bags.entries.take(3))
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      bagName(Bag.values.byName(bag.key)),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                                  Text(
                                    '${number(bag.value[0])} '
                                    '${txt('of', 'من')} '
                                    '${number(bag.value[1])}',
                                    // The line starts with a digit, so bidi
                                    // resolves the paragraph left to right and
                                    // the first number lands on the wrong side:
                                    // 1 من 14 reads as fourteen of one.
                                    textDirection: widget.ar
                                        ? TextDirection.rtl
                                        : TextDirection.ltr,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          if (t.bags.length > 3)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                txt(
                                  '+${t.bags.length - 3} more bags',
                                  arabicCount(
                                    t.bags.length - 3,
                                    one: 'وحقيبة أخرى',
                                    two: 'وحقيبتان أخريان',
                                    few: 'حقائب أخرى',
                                    many: 'حقيبة أخرى',
                                  ),
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      tooltip: txt('Trip options', 'خيارات الرحلة'),
                      icon: const Icon(Icons.more_vert, size: 20),
                      onSelected: (choice) async {
                        if (choice == 'duplicate') {
                          final ok = await model.duplicateTrip(t.id);
                          if (!ok || !mounted) return;
                          setState(() {
                            stage = 4;
                            back = false;
                            byBag = true;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                txt(
                                  'Trip copied with a fresh, unticked list.',
                                  'نُسخت الرحلة بقائمة جديدة بلا علامات.',
                                ),
                              ),
                            ),
                          );
                        } else {
                          await deleteTrip(t);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'duplicate',
                          child: Text(txt('Duplicate trip', 'تكرار الرحلة')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(txt('Delete trip', 'حذف الرحلة')),
                        ),
                      ],
                    ),
                    onTap: () async {
                      final opened = await model.open(t.id);
                      if (!opened || !mounted) return;
                      setState(() {
                        stage = 4;
                        back = false;
                        byBag = true;
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                txt(
                  'Trips stay on this device and reopen with their ticks.',
                  'تبقى الرحلات على هذا الجهاز وتُفتح مع علاماتها.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => setState(() {
                  selected = null;
                  stage = 0;
                }),
                child: Text(txt('Start a new trip', 'ابدأ رحلة جديدة')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> deleteTrip(TripSummary t) async {
    final name = t.destination.isEmpty
        ? local(tripLabels[t.trip]!, widget.ar)
        : t.destination;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(txt('Delete this trip?', 'حذف هذه الرحلة؟')),
        content: Text(name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(txt('Keep it', 'أبقها')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(txt('Delete', 'حذف')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await model.deleteTrip(t.id);
    if (!mounted) return;
    setState(() => stage = model.trip == null ? 0 : 5);
  }

  Widget bagSummary() {
    final items = model.items(returning: false);
    final totals = <Bag, (int, int)>{};
    for (final item in items) {
      final (total, packed) = totals[item.entry.$1] ?? (0, 0);
      totals[item.entry.$1] = (
        total + 1,
        packed + (model.outgoing.contains(item.id) ? 1 : 0),
      );
    }
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: const Color(0xFFDCEEF7),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              txt('What is in the bags', 'ما في الحقائب'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final bag in Bag.values)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() {
                  back = false;
                  byBag = true;
                  bagFilter = bag;
                  stage = 3;
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(child: Text(bagName(bag))),
                      SizedBox(
                        width: 72,
                        child: LinearProgressIndicator(
                          value: (totals[bag]?.$1 ?? 0) == 0
                              ? 0
                              : (totals[bag]!.$2) / totals[bag]!.$1,
                          minHeight: 5,
                          color: const Color(0xFF075864),
                          backgroundColor: const Color(0xFFB9D9E8),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 40,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            pct(
                              ((totals[bag]?.$1 ?? 0) == 0
                                  ? 0
                                  : (100 * (totals[bag]!.$2) / totals[bag]!.$1)
                                        .round()),
                            ),
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget checklist() {
    final all = model.items(returning: back);
    // Tapping a bag on the pass narrows the list to that bag.
    final items = bagFilter == null
        ? all
        : all.where((i) => i.entry.$1 == bagFilter).toList();
    final checks = back ? model.returning : model.outgoing;
    final needle = query.trim().toLowerCase();
    final groups = <String, List<Item>>{};
    for (final item in items) {
      final name = itemName(item);
      if (hidePacked && checks.contains(item.id)) continue;
      if (needle.isNotEmpty && !name.toLowerCase().contains(needle)) continue;
      final group = byBag ? bagName(item.entry.$1) : personName(item.person);
      groups.putIfAbsent(group, () => []).add(item);
    }
    final shown = groups.values.fold(0, (sum, list) => sum + list.length);
    return Column(
      children: [
        // The header was a fixed block above the list. With the keyboard open it
        // had nowhere to go and the body overflowed by a couple of pixels, which
        // a real search showed on screen. Loose and scrollable, it gives the
        // space back instead of overflowing.
        Flexible(
          fit: FlexFit.loose,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    local(tripLabels[model.trip]!, widget.ar),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  // The predicate has to look at the id. `items.where(checks.contains)`
                  // passes the whole Item to a Set<String>, which is always false: the
                  // line read "0 of 56 checked" no matter how many boxes were ticked,
                  // while the boxes themselves were right because they test item.id.
                  Text(
                    txt(
                      '${items.where((i) => checks.contains(i.id)).length} of ${items.length} checked',
                      'تم تجهيز ${number(items.where((i) => checks.contains(i.id)).length)} من أصل ${number(items.length)}',
                    ),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: items.isEmpty
                        ? 0
                        : items.where((i) => checks.contains(i.id)).length /
                              items.length,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  if (items.isNotEmpty &&
                      items.every((i) => checks.contains(i.id))) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('all-packed'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDFF5E9),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.celebration_outlined,
                            color: Color(0xFF0B7A55),
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              txt(
                                'All packed. Have a great trip!',
                                'اكتمل التجهيز. رحلة سعيدة!',
                              ),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0B7A55),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(txt('Outgoing', 'الذهاب')),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(txt('Return', 'العودة')),
                      ),
                    ],
                    selected: {back},
                    onSelectionChanged: (v) => setState(() => back = v.first),
                  ),
                  // Wrap, not a scrolling row: with the active bag chip the row
                  // ran off the edge and clipped the last chip.
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // The active bag filter leads the row: it is the reason
                      // the list is short, and it is how you undo it.
                      if (bagFilter != null) ...[
                        InputChip(
                          label: Text(bagName(bagFilter!)),
                          visualDensity: VisualDensity.compact,
                          onDeleted: () => setState(() => bagFilter = null),
                          deleteButtonTooltipMessage: txt(
                            'Show every bag',
                            'أظهر كل الحقائب',
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      ChoiceChip(
                        label: Text(txt('Bag', 'الحقيبة')),
                        selected: byBag,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => byBag = true),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(txt('Traveller', 'المسافر')),
                        selected: !byBag,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => byBag = false),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(txt('Still to pack', 'المتبقي فقط')),
                        selected: hidePacked,
                        visualDensity: VisualDensity.compact,
                        onSelected: (on) => setState(() => hidePacked = on),
                      ),
                    ],
                  ),
                  if (searching) ...[
                    const SizedBox(height: 8),
                    TextField(
                      autofocus: true,
                      onChanged: (v) => setState(() => query = v),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search, size: 18),
                        hintText: txt(
                          'Type to find an item',
                          'اكتب للبحث عن غرض',
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    txt('Nothing matches that.', 'لا يوجد غرض يطابق ذلك.'),
                    textAlign: TextAlign.center,
                  ),
                ),
              if (needle.isNotEmpty && groups.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    txt('$shown found', 'النتائج: ${number(shown)}'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              for (final group in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          group.key,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      // Packing one bag at a time is how a family packs, so each
                      // section says how far that bag has got.
                      Text(
                        txt(
                          '${group.value.where((i) => checks.contains(i.id)).length} of '
                              '${group.value.length}',
                          '${number(group.value.where((i) => checks.contains(i.id)).length)}'
                              ' من ${number(group.value.length)}',
                        ),
                        // Starts with a digit, so without this the two numbers
                        // land the wrong way round in Arabic.
                        textDirection: widget.ar
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                for (final item
                    in [...group.value]..sort((a, b) {
                      final pa = model.pinned.contains(a.id) ? 0 : 1;
                      final pb = model.pinned.contains(b.id) ? 0 : 1;
                      if (pa != pb) return pa.compareTo(pb);
                      return group.value
                          .indexOf(a)
                          .compareTo(group.value.indexOf(b));
                    }))
                  row(item, checks),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
          child: Column(
            children: [
              Wrap(
                spacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  _FootAction(
                    icon: Icons.add,
                    label: txt('Add item', 'أضف غرضًا'),
                    onPressed: addItem,
                  ),
                  _FootAction(
                    icon: Icons.share_outlined,
                    label: txt('Share list', 'شارك القائمة'),
                    onPressed: shareList,
                  ),
                  _FootAction(
                    icon: Icons.copy_all_outlined,
                    label: txt('Copy list', 'انسخ القائمة'),
                    onPressed: copyList,
                  ),
                ],
              ),
              Wrap(
                spacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  _FootAction(
                    icon: Icons.note_add_outlined,
                    label: txt('Next-trip notes', 'ملاحظات للرحلة المقبلة'),
                    onPressed: notes,
                  ),
                  _FootAction(
                    icon: Icons.refresh,
                    label: txt('New trip', 'رحلة جديدة'),
                    onPressed: () {
                      setState(() {
                        selected = null;
                        stage = 0;
                      });
                      naturalBreak('new-trip');
                    },
                  ),
                  _FootAction(
                    icon: Icons.remove_done_outlined,
                    label: txt('Uncheck all', 'إلغاء تحديد الكل'),
                    onPressed: () => uncheckAll(checks),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// A count reads as a value, not a divider: Arabic-Indic 1 is a bare
  /// stroke, so it needs weight and a tinted pill to be unmistakable between
  /// a plus and a minus.
  Widget countPill(int n, {bool large = false}) {
    final theme = Theme.of(context);
    return Container(
      constraints: BoxConstraints(minWidth: large ? 64 : 48),
      padding: EdgeInsets.symmetric(
        horizontal: large ? 16 : 12,
        vertical: large ? 8 : 5,
      ),
      decoration: BoxDecoration(
        // Solid, not a tint: on the device a pale pill faded into the card and
        // the stroke of 1 could still read as a divider.
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        number(n),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: widget.ar ? 'Almarai' : null,
          fontSize: large ? 26 : 20,
          fontWeight: FontWeight.w800,
          color: theme.colorScheme.onPrimary,
        ),
      ),
    );
  }

  /// Your name for an item wins over the template's, for this trip only.
  String itemName(Item item) =>
      model.renamed[item.id] ?? (widget.ar ? item.entry.$3 : item.entry.$2);

  Widget row(Item item, Set<String> checks) {
    final name = itemName(item);
    final done = checks.contains(item.id);
    final count = model.quantity(item);
    final custom = item.id.startsWith('note:');
    final index = custom ? int.tryParse(item.id.substring(5)) : null;
    return ListTile(
      key: ValueKey(item.id),
      leading: Checkbox(
        value: done,
        onChanged: (value) async {
          setState(() {
            if (value!) {
              checks.add(item.id);
              checksThisVisit++;
            } else {
              checks.remove(item.id);
            }
          });
          await model.save();
        },
      ),
      title: Text(
        name,
        style: done
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: Theme.of(context).disabledColor,
              )
            : null,
      ),
      // With one traveller every row would say "البالغ 1" - a label that
      // repeats the only person there is. Keep the row to what differs.
      subtitle: byBag
          ? (model.adults + model.kids > 1
                ? Text(personName(item.person))
                : null)
          : Text(bagName(item.entry.$1)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (count > 1)
            TextButton(
              onPressed: () => editQuantity(item),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '×${number(count)}',
                  style: TextStyle(
                    fontFamily: widget.ar ? 'Almarai' : null,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: txt('Item options', 'خيارات الغرض'),
            icon: const Icon(Icons.more_vert, size: 20),
            onSelected: (choice) async {
              switch (choice) {
                case 'rename':
                  if (index != null) {
                    await renameItem(index);
                  } else {
                    await renameAnyItem(item);
                  }
                case 'original':
                  await model.renameItem(item.id, '');
                  if (mounted) setState(() {});
                case 'pin':
                  await model.togglePinned(item.id);
                  if (mounted) setState(() {});
                case 'allQty':
                  await model.setQuantityForAll(item, model.quantity(item));
                  if (mounted) setState(() {});
                case 'remove':
                  await removeItem(item);
                case 'delete':
                  if (index != null) {
                    await model.removeExtra(index);
                    if (mounted) setState(() {});
                  }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'rename',
                child: Text(txt('Rename', 'إعادة تسمية')),
              ),
              if (index == null &&
                  item.person != null &&
                  model.adults + model.kids > 1)
                PopupMenuItem(
                  value: 'allQty',
                  child: Text(
                    txt(
                      'Same count for every traveller',
                      'نفس العدد لكل المسافرين',
                    ),
                  ),
                ),
              PopupMenuItem(
                value: 'pin',
                child: Text(
                  model.pinned.contains(item.id)
                      ? txt('Put it back', 'أعده إلى موضعه')
                      : txt('Move to top', 'قدّمه إلى الأعلى'),
                ),
              ),
              if (index == null && model.renamed.containsKey(item.id))
                PopupMenuItem(
                  value: 'original',
                  child: Text(
                    txt('Use the original name', 'استخدم الاسم الأصلي'),
                  ),
                ),
              if (index == null)
                PopupMenuItem(
                  value: 'remove',
                  child: Text(
                    txt('Remove from this trip', 'أزل من هذه الرحلة'),
                  ),
                ),
              if (index != null)
                PopupMenuItem(
                  value: 'delete',
                  child: Text(txt('Delete', 'حذف')),
                ),
            ],
          ),
        ],
      ),
      onTap: () async {
        setState(() {
          if (done) {
            checks.remove(item.id);
          } else {
            checks.add(item.id);
            checksThisVisit++;
          }
        });
        await model.save();
      },
      onLongPress: () => editQuantity(item),
    );
  }

  /// Nights and travellers, with a separator that reads cleanly in Arabic.
  String tripLine() =>
      '${nightsLabel()}${widget.ar ? '، ' : ' · '}${travellersLabel()}';

  String nightsLabel() {
    final n = model.nights;
    if (!widget.ar) return n == 1 ? '1 night' : '$n nights';
    // Zero takes the singular: a day trip has no nights, and 0 ليالٍ reads
    // wrong the moment a user clears their dates.
    if (n == 0) return '${number(0)} ليلة';
    if (n == 1) return 'ليلة واحدة';
    if (n == 2) return 'ليلتان';
    // One and two are the numbers themselves; the few and many forms follow
    // the last two digits, so 103 nights takes the plural and 111 the
    // singular.
    final rest = n % 100;
    if (rest >= 3 && rest <= 10) return '${number(n)} ليالٍ';
    return '${number(n)} ليلة';
  }

  String travellersLabel() {
    final n = model.adults + model.kids;
    if (!widget.ar) return n == 1 ? '1 traveller' : '$n travellers';
    if (n == 0) return '${number(0)} مسافر';
    if (n == 1) return 'مسافر واحد';
    if (n == 2) return 'مسافران';
    return n <= 10 ? '${number(n)} مسافرين' : '${number(n)} مسافر';
  }

  Future<void> editQuantity(Item item) async {
    final name = widget.ar ? item.entry.$3 : item.entry.$2;
    var value = model.quantity(item);
    var follow = model.isPerDay(item);
    final isExtra = item.id.startsWith('note:');
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: value > 1 ? () => update(() => value--) : null,
                    tooltip: txt('One fewer', 'أنقص واحدًا'),
                    icon: const Icon(Icons.remove),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: countPill(value, large: true),
                  ),
                  IconButton(
                    onPressed: value < 30 ? () => update(() => value++) : null,
                    tooltip: txt('One more', 'أضف واحدًا'),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: follow,
                title: Text(txt('One per day', 'واحد لكل يوم')),
                subtitle: Text(
                  txt('Follows the trip length', 'يتبع عدد ليالي الرحلة'),
                ),
                onChanged: (on) => update(() {
                  follow = on;
                  if (on) value = model.nights.clamp(1, 14);
                }),
              ),
              if (!isExtra)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(ctx).pop('delete'),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(ctx).colorScheme.error,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(
                      txt('Remove from this trip', 'احذف من هذه الرحلة'),
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(txt('Cancel', 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: Text(txt('Save', 'حفظ')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || saved == null) return;
    if (saved == 'delete') {
      await removeItem(item);
      return;
    }
    if (follow) {
      await model.followNights(item, true);
    } else {
      await model.setQuantity(item, value);
    }
    if (mounted) setState(() {});
  }

  Future<void> addItem() async {
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => _AddItemDialog(ar: widget.ar, known: model.knownExtras),
    );
    if (!mounted || text == null || text.isEmpty) return;
    await model.addExtra(text);
    if (mounted) setState(() {});
  }

  /// Renaming a template item keeps its tick, its quantity and its bag: only
  /// the words change, and the original name is one tap away.
  Future<void> renameAnyItem(Item item) async {
    var typed = itemName(item);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(txt('Rename item', 'إعادة تسمية الغرض')),
        content: TextField(
          controller: TextEditingController(text: typed),
          maxLength: 80,
          onChanged: (v) => typed = v,
          decoration: InputDecoration(labelText: txt('Item', 'الغرض')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(txt('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(typed.trim()),
            child: Text(txt('Save', 'حفظ')),
          ),
        ],
      ),
    );
    if (!mounted || text == null) return;
    await model.renameItem(item.id, text);
    if (mounted) setState(() {});
  }

  Future<void> renameItem(int index) async {
    if (index < 0 || index >= model.extras.length) return;
    var typed = model.extras[index];
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(txt('Rename item', 'إعادة تسمية الغرض')),
        content: TextField(
          controller: TextEditingController(text: typed),
          maxLength: 80,
          onChanged: (v) => typed = v,
          decoration: InputDecoration(labelText: txt('Item', 'الغرض')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(txt('Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(typed.trim()),
            child: Text(txt('Save', 'حفظ')),
          ),
        ],
      ),
    );
    if (!mounted || text == null || text.isEmpty) return;
    await model.renameExtra(index, text);
    if (mounted) setState(() {});
  }

  /// Hides a template item for this trip, with a way back.
  Future<void> removeItem(Item item) async {
    final name = widget.ar ? item.entry.$3 : item.entry.$2;
    await model.removeItem(item.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          txt('$name removed from this trip', 'حُذف «$name» من هذه الرحلة'),
        ),
        action: SnackBarAction(
          label: txt('Undo', 'تراجع'),
          onPressed: () async {
            await model.restoreItem(item.id);
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  String listText() {
    final buffer = StringBuffer()
      ..writeln(
        '${local(tripLabels[model.trip]!, widget.ar)} — ${back ? txt('Return', 'العودة') : txt('Outgoing', 'الذهاب')}',
      );
    if (model.destination.isNotEmpty) buffer.writeln(model.destination);
    buffer.writeln(tripLine());
    Bag? bag;
    for (final item in model.items(returning: back)) {
      if (item.entry.$1 != bag) {
        bag = item.entry.$1;
        buffer.writeln('\n[${bagName(bag)}]');
      }
      final done = (back ? model.returning : model.outgoing).contains(item.id);
      final count = model.quantity(item);
      buffer.writeln(
        '${done ? '[x]' : '[ ]'} ${itemName(item)}'
        '${count > 1 ? ' ×${number(count)}' : ''}',
      );
    }
    return buffer.toString();
  }

  Future<void> shareList() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: listText(),
        subject: local(tripLabels[model.trip]!, widget.ar),
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
    naturalBreak('shared-list');
  }

  /// One tap clears this leg's ticks (competitors make unchecking a
  /// whole list painful); undo restores them exactly.
  Future<void> uncheckAll(Set<String> checks) async {
    if (checks.isEmpty) return;
    final before = await model.uncheckAll(returning: back);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(txt('All ticks cleared.', 'أُلغيت كل العلامات.')),
        action: SnackBarAction(
          label: txt('Undo', 'تراجع'),
          onPressed: () async {
            await model.restoreChecks(before, returning: back);
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  Future<void> copyList() async {
    await Clipboard.setData(ClipboardData(text: listText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(txt('List copied', 'نُسخت القائمة'))),
    );
    naturalBreak('copied-list');
  }

  String bagName(Bag bag) => switch (bag) {
    Bag.day => txt('Day bag', 'حقيبة اليد'),
    Bag.caseBag => txt('Suitcase', 'حقيبة السفر'),
    Bag.shared => txt('Shared bag', 'الحقيبة المشتركة'),
  };
  String personName(int? person) {
    if (person == null) return txt('Shared', 'مشترك');
    if (person < model.adults) {
      if (model.adults == 1) return txt('Adult', 'البالغ');
      return txt('Adult ${person + 1}', 'البالغ ${number(person + 1)}');
    }
    final travellers = model.adults + model.kids;
    if (travellers == model.adults + 1) return txt('Child', 'الطفل');
    return txt(
      'Child ${person - model.adults + 1}',
      'الطفل ${number(person - model.adults + 1)}',
    );
  }

  Future<void> notes() => showDialog<void>(
    context: context,
    builder: (ctx) {
      var typed = '';
      return StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(txt('Next-trip notes', 'ملاحظات للرحلة المقبلة')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  txt(
                    'Forgot something? Save it here and it will appear in the next list.',
                    'هل نسيت شيئًا؟ احفظه هنا ليظهر في القائمة المقبلة.',
                  ),
                ),
                for (final note in model.carry)
                  ListTile(
                    title: Text(note),
                    trailing: IconButton(
                      tooltip: txt('Remove', 'حذف'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await model.forget(note);
                        if (ctx.mounted) update(() {});
                      },
                    ),
                  ),
                TextField(
                  maxLength: 100,
                  onChanged: (value) => typed = value.trim(),
                  decoration: InputDecoration(
                    labelText: txt('Missed item', 'الغرض الذي نسيته'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(txt('Close', 'إغلاق')),
            ),
            FilledButton(
              onPressed: () async {
                if (typed.isEmpty) return;
                await model.note(typed);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(txt('Save for next trip', 'احفظ للرحلة المقبلة')),
            ),
          ],
        ),
      );
    },
  );

  Widget settingsScreen() {
    final theme = Theme.of(context);
    Widget tile({
      required Key key,
      required IconData icon,
      required String title,
      String? subtitle,
      required VoidCallback onTap,
    }) => Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        key: key,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(icon, size: 30, color: theme.colorScheme.primary),
        title: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        subtitle: subtitle == null
            ? null
            : Text(subtitle, style: const TextStyle(fontSize: 15)),
        trailing: const Icon(Icons.chevron_right, size: 26),
        onTap: onTap,
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        tile(
          key: const ValueKey('settings-language'),
          icon: Icons.translate,
          title: txt('Language', 'اللغة'),
          subtitle: txt('English', 'العربية'),
          onTap: widget.changeLanguage,
        ),
        if (!ProStore.instance.pro)
          tile(
            key: const ValueKey('settings-upgrade'),
            icon: Icons.workspace_premium_outlined,
            title: txt(IapConfig.titleEn, IapConfig.titleAr),
            subtitle: txt(
              'All eight templates, no ads',
              'القوالب الثمانية كلها، بلا إعلانات',
            ),
            onTap: () async {
              await upgrade.openLockedFeature(context, ar: widget.ar);
              if (mounted) setState(() {});
            },
          ),
        tile(
          key: const ValueKey('settings-restore'),
          icon: Icons.restore_outlined,
          title: txt('Restore purchases', 'استعادة المشتريات'),
          onTap: () async {
            final ok = await ProStore.instance.restore();
            if (!mounted) return;
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  ok
                      ? txt('Purchases restored.', 'تمت استعادة المشتريات.')
                      : txt(
                          'No purchase found to restore.',
                          'لا توجد عملية شراء لاستعادتها.',
                        ),
                ),
              ),
            );
          },
        ),
        tile(
          key: const ValueKey('settings-whatsapp'),
          icon: Icons.chat_outlined,
          title: txt('WhatsApp', 'واتساب'),
          subtitle: txt('Message us on WhatsApp', 'راسلنا على واتساب'),
          onTap: () => launchUrl(
            Uri.parse(AppConfig.whatsappUrl(ar: widget.ar)),
            mode: LaunchMode.externalApplication,
          ),
        ),
        tile(
          key: const ValueKey('settings-privacy'),
          icon: Icons.privacy_tip_outlined,
          title: txt('Privacy policy', 'سياسة الخصوصية'),
          onTap: () => launchUrl(
            Uri.parse(policyPrivacyUrl),
            mode: LaunchMode.externalApplication,
          ),
        ),
        tile(
          key: const ValueKey('settings-terms'),
          icon: Icons.description_outlined,
          title: txt('Terms of Use (EULA)', 'شروط الاستخدام'),
          onTap: () => launchUrl(
            Uri.parse(policyTermsUrl),
            mode: LaunchMode.externalApplication,
          ),
        ),
        tile(
          key: const ValueKey('settings-about'),
          icon: Icons.info_outline,
          title: txt('About', 'حول التطبيق'),
          subtitle: '${txt('Version', 'الإصدار')} $appVersionLabel',
          onTap: about,
        ),
      ],
    );
  }

  Future<void> about() => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(txt('About this list', 'حول هذه القائمة')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              txt(
                'Lists and notes stay on this device. These are packing suggestions, not weather, visa, airline, medical or religious advice.',
                'تبقى قوائمك وملاحظاتك على جهازك. هذه اقتراحات للتجهيز، وليست إرشادات للطقس أو التأشيرات أو شركات الطيران، ولا نصائح طبية أو دينية.',
              ),
            ),
            TextButton.icon(
              key: const ValueKey('about-whatsapp'),
              onPressed: () => launchUrl(
                Uri.parse(AppConfig.whatsappUrl(ar: widget.ar)),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.chat_outlined),
              label: Text(txt('WhatsApp', 'واتساب')),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(policyPrivacyUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(txt('Privacy policy', 'سياسة الخصوصية')),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(policyTermsUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(txt('Terms of use', 'شروط الاستخدام')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(txt('Close', 'إغلاق')),
        ),
      ],
    ),
  );
}

/// A compact footer action: small text, tight padding, still a full tap target.
class _FootAction extends StatelessWidget {
  const _FootAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        textStyle: const TextStyle(fontFamily: 'Almarai', fontSize: 13),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

/// Add-your-own-item dialog. Your earlier trips' items are offered as chips so
/// the common case is one tap, and the field is still there for anything new.
class _AddItemDialog extends StatefulWidget {
  const _AddItemDialog({required this.ar, required this.known});

  final bool ar;
  final List<String> known;

  @override
  State<_AddItemDialog> createState() => _AddItemDialogState();
}

class _AddItemDialogState extends State<_AddItemDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String txt(String en, String ar) => widget.ar ? ar : en;

  @override
  Widget build(BuildContext context) {
    final known = widget.known.take(6).toList();
    return AlertDialog(
      title: Text(txt('Add your own item', 'أضف غرضًا خاصًا بك')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: known.isEmpty,
            maxLength: 80,
            decoration: InputDecoration(labelText: txt('Item', 'الغرض')),
          ),
          if (known.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              txt('From earlier trips', 'من رحلات سابقة'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final text in known)
                  ActionChip(
                    label: Text(text),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _controller.text = text;
                      _controller.selection = TextSelection.collapsed(
                        offset: text.length,
                      );
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(txt('Cancel', 'إلغاء')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(txt('Add', 'أضف')),
        ),
      ],
    );
  }
}

/// A date that says it can be changed. Tapping anywhere on the row opens the
/// picker, so nobody has to hunt for the one icon that edits it.
class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.editHint,
    required this.onTap,
    this.dark = true,
  });

  final IconData icon;
  final String label;
  final String value;
  final String editHint;
  final VoidCallback onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = dark ? const Color(0xFFCDEFFF) : theme.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(color: fg),
                  ),
                  Text(
                    value,
                    textDirection: Directionality.of(context),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: dark ? Colors.white : theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            // The hint and its icon are one control, so they sit in one row
            // with a real gap: side by side with no space they read as a
            // single mangled glyph, in either language.
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  editHint,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.edit_calendar_outlined, size: 18, color: fg),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
