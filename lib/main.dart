import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'packing.dart';
import 'templates.dart';
import 'upgrade/upgrade_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PackingApp(model: Packing(await SharedPreferences.getInstance())));
}

class PackingApp extends StatefulWidget {
  const PackingApp({
    super.key,
    required this.model,
    this.storeOffers = const NoStoreOffers(),
  });
  final Packing model;
  final StoreOffers storeOffers;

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
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF176465),
      fontFamily: ar ? "Almarai" : "Noto Sans",
      fontFamilyFallback: const ["Almarai", "Noto Sans"],
      useMaterial3: true,
    ),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xFF176465),
      fontFamily: ar ? "Almarai" : "Noto Sans",
      fontFamilyFallback: const ["Almarai", "Noto Sans"],
      brightness: Brightness.dark,
    ),
    home: PackingHome(
      model: widget.model,
      ar: ar,
      storeOffers: widget.storeOffers,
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
  });
  final Packing model;
  final bool ar;
  final VoidCallback changeLanguage;
  final StoreOffers storeOffers;
  @override
  State<PackingHome> createState() => _PackingHomeState();
}

class _PackingHomeState extends State<PackingHome> {
  late final upgrade = UpgradePrompt(widget.storeOffers);
  Packing get model => widget.model;
  String txt(String en, String ar) => widget.ar ? ar : en;
  late int stage = model.trip == null ? 0 : 3;
  Trip? selected;
  int adults = 1, kids = 0;
  final conditions = <Condition>{};
  bool back = false, byBag = true;

  @override
  Widget build(BuildContext context) {
    final screen = [
      txt('What kind of trip?', 'ما نوع الرحلة؟'),
      txt('Who is going?', 'من سيسافر؟'),
      txt('What should we plan for?', 'ما ظروف الرحلة؟'),
      txt('Your packing list', 'قائمة تجهيز السفر'),
    ][stage];
    return Scaffold(
      appBar: AppBar(
        title: Text(screen),
        leading: stage > 0 && stage < 3
            ? BackButton(onPressed: () => setState(() => stage--))
            : null,
        actions: [
          TextButton(
            onPressed: widget.changeLanguage,
            child: Text(
              widget.ar ? 'English' : 'عربي',
              style: TextStyle(fontFamily: widget.ar ? 'Noto Sans' : 'Almarai'),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: txt('About', 'حول التطبيق'),
            onPressed: about,
          ),
        ],
      ),
      body: SafeArea(
        child: switch (stage) {
          0 => tripChoice(),
          1 => travellers(),
          2 => options(),
          _ => checklist(),
        },
      ),
    );
  }

  Widget tripChoice() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (model.trip != null)
        OutlinedButton.icon(
          onPressed: () => setState(() => stage = 3),
          icon: const Icon(Icons.inventory_2_outlined),
          label: Text(txt('Resume current list', 'متابعة القائمة الحالية')),
        ),
      Text(
        txt(
          'Choose a template. You do not need to add a destination or sign in.',
          'اختر نموذجًا. لا حاجة لإدخال وجهة أو تسجيل الدخول.',
        ),
      ),
      const SizedBox(height: 12),
      for (final (i, trip) in Trip.values.indexed)
        Card(
          child: ListTile(
            leading: Icon(
              [
                Icons.location_city,
                Icons.beach_access_outlined,
                Icons.ac_unit,
                Icons.home_outlined,
                Icons.groups_outlined,
                Icons.luggage_outlined,
              ][i],
            ),
            title: Text(local(tripLabels[trip]!, widget.ar)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() {
              selected = trip;
              stage = 1;
            }),
          ),
        ),
    ],
  );

  Widget travellers() => step(
    [
      Text(
        txt(
          'Give each person their own section. Shared items are listed once.',
          'لكل مسافر قسمه الخاص، والأغراض المشتركة تُدرج مرة واحدة.',
        ),
      ),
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
      title: Text(title),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: n > min ? () => set(n - 1) : null,
            tooltip: txt('Remove one', 'إنقاص واحد'),
            icon: const Icon(Icons.remove),
          ),
          Text('$n', style: Theme.of(context).textTheme.titleLarge),
          IconButton(
            onPressed: n < 8 ? () => set(n + 1) : null,
            tooltip: txt('Add one', 'إضافة واحد'),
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
          'Choose only what applies. No weather lookup.',
          'اختر ما ينطبق فقط. لا نجلب توقعات الطقس.',
        ),
      ),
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
      await model.start(selected!, adults, kids, conditions);
      if (mounted) {
        setState(() {
          stage = 3;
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
          child: FilledButton(onPressed: next, child: Text(label)),
        ),
      ),
    ],
  );

  Widget checklist() {
    final items = model.items(returning: back);
    final checks = back ? model.returning : model.outgoing;
    final groups = <String, List<Item>>{};
    for (final item in items) {
      final name = byBag ? bagName(item.entry.$1) : personName(item.person);
      groups.putIfAbsent(name, () => []).add(item);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                local(tripLabels[model.trip]!, widget.ar),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                txt(
                  '${checks.length} of ${items.length} checked',
                  '${checks.length} من ${items.length} عليها علامة',
                ),
              ),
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
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(txt('By bag', 'حسب الحقيبة')),
                    selected: byBag,
                    onSelected: (_) => setState(() => byBag = true),
                  ),
                  ChoiceChip(
                    label: Text(txt('By traveller', 'حسب المسافر')),
                    selected: !byBag,
                    onSelected: (_) => setState(() => byBag = false),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final group in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    group.key,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final item in group.value)
                  CheckboxListTile(
                    key: ValueKey(item.id),
                    title: Text(widget.ar ? item.entry.$3 : item.entry.$2),
                    subtitle: Text(
                      byBag ? personName(item.person) : bagName(item.entry.$1),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    value: checks.contains(item.id),
                    onChanged: (value) async {
                      setState(
                        () => value!
                            ? checks.add(item.id)
                            : checks.remove(item.id),
                      );
                      await model.save();
                      if (mounted &&
                          value == true &&
                          !back &&
                          checks.length == 1) {
                        await upgrade.afterFirstValue(context, ar: widget.ar);
                      }
                    },
                  ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: notes,
                icon: const Icon(Icons.note_add_outlined),
                label: Text(txt('Next-trip notes', 'ملاحظات للرحلة المقبلة')),
              ),
              TextButton(
                onPressed: () => setState(() {
                  selected = null;
                  stage = 0;
                }),
                child: Text(txt('New trip', 'رحلة جديدة')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String bagName(Bag bag) => switch (bag) {
    Bag.day => txt('Day bag', 'حقيبة اليد'),
    Bag.caseBag => txt('Suitcase', 'حقيبة السفر'),
    Bag.shared => txt('Shared bag', 'الحقيبة المشتركة'),
  };
  String personName(int? person) {
    if (person == null) return txt('Shared', 'مشترك');
    if (person < model.adults) {
      return txt('Adult ${person + 1}', 'بالغ ${person + 1}');
    }
    return txt(
      'Child ${person - model.adults + 1}',
      'طفل ${person - model.adults + 1}',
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
            TextButton(
              onPressed: () => launchUrl(
                Uri.https('roidnet.com', '/links/app-privacy.html'),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(txt('Privacy policy', 'سياسة الخصوصية')),
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.https('roidnet.com', '/links/app-terms.html'),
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
