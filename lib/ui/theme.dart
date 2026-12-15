import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Lume: light falling on things. Dark glass and white text over the photo,
/// and one daylight yellow that means "here, now" (the selected object, the
/// Save button, a saved word).
abstract final class Lume {
  /// The one accent, and the text that goes on it.
  static const daylight = Color(0xFFFFD84D), onDaylight = Color(0xFF1A1A1A);

  /// Sticker glass: black 55 %, so white text stays ≥ 4.5:1 on a white wall.
  static const glass = Color(0x8C000000);

  /// The word card's glass, and the page background.
  static const sheet = Color(0xCC121212), night = Color(0xFF0B0B0B);

  /// Quiet surfaces on [night] (rows, chips, the speaker button).
  static const raised = Color(0x1FFFFFFF);

  /// Secondary text: white 70 %.
  static const dim = Color(0xB3FFFFFF);

  /// Outside the selected object.
  static const dimPhoto = Color(0x99000000);

  static const blur = 12.0;

  /// Sheets and big buttons.
  static const radius = 20.0;

  static const font = 'Atkinson Hyperlegible Next';

  static ThemeData theme() {
    const scheme = ColorScheme.dark(
      primary: daylight,
      onPrimary: onDaylight,
      secondary: Colors.white,
      onSecondary: onDaylight,
      secondaryContainer: raised,
      onSecondaryContainer: Colors.white,
      tertiary: daylight,
      surface: night,
      onSurface: Colors.white,
      onSurfaceVariant: dim,
      surfaceContainerHigh: Color(0xFF1C1C1C),
      surfaceContainerHighest: Color(0xFF262626),
      outline: Colors.white38,
      outlineVariant: Colors.white24,
    );
    final big = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    const label = TextStyle(
      fontFamily: font,
      fontSize: 17,
      fontWeight: FontWeight.w700,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: night,
      appBarTheme: const AppBarTheme(
        backgroundColor: night,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: daylight,
          foregroundColor: onDaylight,
          disabledBackgroundColor: raised,
          disabledForegroundColor: Colors.white38,
          minimumSize: const Size.fromHeight(56),
          shape: big,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white38),
          shape: big,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: Colors.white),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: daylight,
        textColor: onDaylight,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: big,
      ),
    );
  }

  /// Lists the font's licence on the app's licence page.
  static void registerFontLicence() {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const [
        font,
      ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    });
  }
}

/// Frosted dark glass behind [child], clipped to [shape].
///
/// If the blur turns out slow on cheap phones, drop the BackdropFilter and
/// use plain black 60 % instead.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.shape = const StadiumBorder(),
    this.color = Lume.glass,
  });

  final Widget child;
  final ShapeBorder shape;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: Lume.blur, sigmaY: Lume.blur),
        child: ColoredBox(color: color, child: child),
      ),
    );
  }
}

/// A round glass icon button for the controls over the photo.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Glass(
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        color: Colors.white,
        disabledColor: Colors.white38,
        constraints: BoxConstraints.tight(Size.square(size)),
        icon: icon,
        onPressed: onPressed,
      ),
    );
  }
}

/// A filled daylight dot: the word is saved.
class SavedDot extends StatelessWidget {
  const SavedDot({super.key, this.size = 7});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      color: Lume.daylight,
      shape: BoxShape.circle,
    ),
  );
}

/// A hollow daylight ring: the word is due for review.
class DueRing extends StatelessWidget {
  const DueRing({super.key, this.size = 9});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Lume.daylight, width: size * 0.2),
    ),
  );
}

/// "nomeo" with both o's drawn as daylight focus rings.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    final text = TextStyle(
      fontFamily: Lume.font,
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      height: 1,
      letterSpacing: 0.2,
    );
    Widget o() => Container(
      width: size * 0.62,
      height: size * 0.62,
      margin: EdgeInsets.symmetric(horizontal: size * 0.05),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Lume.daylight, width: size * 0.09),
      ),
      alignment: Alignment.center,
      child: SavedDot(size: size * 0.12),
    );
    return Semantics(
      label: 'nomeo',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('n', style: text),
            o(),
            Text('me', style: text),
            o(),
          ],
        ),
      ),
    );
  }
}
