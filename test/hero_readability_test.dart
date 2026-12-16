import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_packinglist/travel_art.dart';

/// Muhammad's screenshot of 1.0.2+5 (2026-12-16): the hero title was
/// unreadable because the plane, sun, suitcase and dotted path were
/// painted over the letters. The art now lives in its own side strip;
/// this test pins that the text and the strip never overlap, in both
/// directions.
void main() {
  for (final rtl in [true, false]) {
    testWidgets('hero text never overlaps the art strip (rtl=$rtl)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: TravelHero(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 18, 16, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'جهّز حقيبتك خطوة بخطوة',
                          key: ValueKey('hero-title'),
                          style: TextStyle(fontSize: 22, height: 1.3),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'اختر رحلتك، ونجهّز لك القائمة.',
                          key: ValueKey('hero-subtitle'),
                          style: TextStyle(fontSize: 16, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final strip = tester.getRect(
        find.byKey(const ValueKey('hero-art-strip')),
      );
      for (final key in ['hero-title', 'hero-subtitle']) {
        final text = tester.getRect(find.byKey(ValueKey(key)));
        expect(
          text.overlaps(strip),
          isFalse,
          reason: '$key overlaps the art strip (rtl=$rtl)',
        );
      }
    });
  }
}
