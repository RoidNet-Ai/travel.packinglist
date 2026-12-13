import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_packinglist/main.dart';

/// The status bar icons must contrast with the surface under the AppBar.
/// Flutter estimates that from the bar colour, so a light cream bar can end up
/// with white icons that disappear. These tests pin the overlay to the theme.
void main() {
  for (final dark in [false, true]) {
    testWidgets('${dark ? 'dark' : 'light'} status bar icons follow the bar', (
      tester,
    ) async {
      final theme = packingTheme(ar: true, dark: dark);
      final surface = theme.appBarTheme.backgroundColor!;
      final light = surface.computeLuminance() >= 0.5;

      final themed = theme.appBarTheme.systemOverlayStyle;
      expect(themed, isNotNull, reason: 'no overlay style on the AppBar theme');
      expect(
        themed!.statusBarIconBrightness,
        light ? Brightness.dark : Brightness.light,
        reason:
            'theme overlay does not follow the ${dark ? 'dark' : 'light'} bar',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            appBar: AppBar(title: const Text('x')),
            body: const SizedBox(),
          ),
        ),
      );

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(
        region.value.statusBarIconBrightness,
        light ? Brightness.dark : Brightness.light,
        reason: 'the rendered bar draws the wrong icon colour',
      );
      expect(region.value.statusBarColor, Colors.transparent);
    });
  }
}
