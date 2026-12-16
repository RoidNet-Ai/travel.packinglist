import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/app_config.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// Muhammad's phone rule (2026-12-15, all apps): in-app contact is the
/// Syrian WhatsApp number only, as a button that opens the chat; the
/// number is never rendered as text, and the Turkish store-contact
/// number never enters lib/ (store metadata only).
void main() {
  // Built in pieces so this file does not itself print the numbers.
  final syrian =
      '963'
      '933025098';
  final turkish =
      '9055'
      '10185488';

  test('the WhatsApp URL is the Syrian number, in AppConfig only', () {
    expect(AppConfig.whatsappUrl(ar: true), contains('wa.me/$syrian'));
    expect(AppConfig.whatsappUrl(ar: false), contains('wa.me/$syrian'));
    // Approved development-intent wording, never app-notes/feedback.
    expect(
      Uri.decodeComponent(AppConfig.whatsappUrl(ar: true)),
      contains('أرغب في الاستفسار عن خدمات تطوير التطبيقات'),
    );
    expect(
      Uri.decodeComponent(AppConfig.whatsappUrl(ar: false)),
      contains('custom app development services'),
    );
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final src = file.readAsStringSync();
      expect(
        src.contains(turkish),
        isFalse,
        reason: 'Turkish store number leaked into ${file.path}',
      );
      if (!file.path.endsWith('app_config.dart')) {
        expect(
          src.contains(syrian),
          isFalse,
          reason: 'Syrian number outside AppConfig: ${file.path}',
        );
        expect(
          src.contains('wa.me'),
          isFalse,
          reason: 'WhatsApp link outside AppConfig: ${file.path}',
        );
      }
    }
  });

  testWidgets('settings shows a WhatsApp button and no phone number', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await tester.pumpWidget(PackingApp(model: Packing(prefs)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-settings')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-whatsapp')), findsOneWidget);
    for (final widget in tester.widgetList<Text>(find.byType(Text))) {
      final data = widget.data ?? widget.textSpan?.toPlainText() ?? '';
      expect(
        data.contains(syrian) || data.contains(turkish),
        isFalse,
        reason: 'a phone number is rendered as text: $data',
      );
      expect(
        RegExp(r'\+\d{9,}').hasMatch(data),
        isFalse,
        reason: 'a phone-shaped number is rendered as text: $data',
      );
    }
  });
}
