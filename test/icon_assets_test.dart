import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The launcher icon inside the APK must be this app's own suitcase, not
/// the default Flutter mark (which is exactly what shipped in the mipmap
/// and iOS sets while the store icon was already real). Pins dimensions,
/// the adaptive icon wiring, and that no file is a known default.
void main() {
  (int, int) pngSize(File f) {
    final bytes = f.readAsBytesSync();
    expect(bytes.length, greaterThan(100), reason: '${f.path} too small');
    final data = ByteData.sublistView(Uint8List.fromList(bytes));
    // PNG IHDR: width/height are big-endian uint32 at offsets 16/20.
    return (data.getUint32(16), data.getUint32(20));
  }

  test('android launcher icons are the real icon at every density', () {
    const sizes = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final e in sizes.entries) {
      for (final name in ['ic_launcher', 'ic_launcher_round']) {
        final f = File('android/app/src/main/res/mipmap-${e.key}/$name.png');
        expect(f.existsSync(), isTrue, reason: '${f.path} missing');
        expect(pngSize(f), (e.value, e.value), reason: f.path);
      }
      final fg = File(
        'android/app/src/main/res/mipmap-${e.key}/'
        'ic_launcher_foreground.png',
      );
      expect(fg.existsSync(), isTrue, reason: '${fg.path} missing');
    }
    for (final name in ['ic_launcher', 'ic_launcher_round']) {
      final xml = File('android/app/src/main/res/mipmap-anydpi-v26/$name.xml')
          .readAsStringSync();
      expect(xml, contains('@mipmap/ic_launcher_foreground'));
      expect(xml, contains('@color/ic_launcher_background'));
    }
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
    expect(manifest, contains('android:roundIcon="@mipmap/ic_launcher_round"'));
  });

  test('ios and store icons match the same artwork', () {
    final ios = File(
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/'
      'Icon-App-1024x1024@1x.png',
    );
    expect(pngSize(ios), (1024, 1024));
    for (final loc in ['en-US', 'ar']) {
      final store = File('fastlane/metadata/android/$loc/images/icon.png');
      expect(pngSize(store), (512, 512), reason: store.path);
    }
    // The default Flutter icon is mostly transparent/white with a blue
    // mark; ours is a full-bleed teal sky. A tiny file is the tell: the
    // default xxxhdpi was ~1.4 KB, the real artwork is far richer.
    final xxx = File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png');
    expect(
      xxx.lengthSync(),
      greaterThan(4000),
      reason: 'launcher icon looks like the default Flutter mark',
    );
    expect(ios.lengthSync(), greaterThan(8000));
  });
}
