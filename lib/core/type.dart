import 'package:material_ui/material_ui.dart';

/// The face a button label is drawn in.
///
/// A ButtonStyle.textStyle is applied as the root style for its label, so it
/// does not inherit the theme's fontFamily. A bare `TextStyle(fontSize: 18)`
/// there resolves to the default face, and this app's bundled Noto Sans is the
/// Latin-only cut: Arabic set in it draws as hollow boxes. Every button style
/// names its family through here instead.
TextStyle packingButtonLabel(bool ar, double fontSize, FontWeight weight) =>
    TextStyle(
      fontFamily: ar ? 'Almarai' : 'Noto Sans',
      fontFamilyFallback: const ['Almarai', 'Noto Sans'],
      fontSize: fontSize,
      fontWeight: weight,
    );
