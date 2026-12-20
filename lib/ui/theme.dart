import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Monochrome: ink on paper. The photo is the only colour on screen; the
/// app around it is black and white, except for one yellow mark ([accent]).
abstract final class Lume {
  /// Paper: every light surface (pages, the word card, dialogs).
  static const paper = Color(0xFFF7F6F2);

  /// Ink: text, the primary button, marks on paper. 17:1 on paper.
  static const ink = Color(0xFF141414);

  /// Secondary text on paper. 6.1:1.
  static const graphite = Color(0xFF5E5D58);

  /// Hairlines on paper: borders of rows, tags and tiles (never text).
  static const line = Color(0xFFDDDBD4);

  /// The one colour: only the wordmark's rings and the saved dot.
  static const accent = Color(0xFFFFD84D);

  /// A muted error tone on paper (5.9:1), for the rare message that failed.
  static const error = Color(0xFFA3362B);

  /// The same on the dark camera (5.6:1 on black glass).
  static const errorOnDark = Color(0xFFFF9C8F);

  /// Sticker and control glass over the photo: black 60 %, so white text
  /// stays 6.4:1 even on the white wall.
  static const glass = Color(0x99000000);

  /// The camera's own background (behind the photo).
  static const night = Color(0xFF0B0B0B);

  /// Secondary text on the photo or on [night]: white 72 %.
  static const dim = Color(0xB8FFFFFF);

  /// Outside the selected object.
  static const dimPhoto = Color(0x99000000);

  static const blur = 12.0;

  /// Buttons, rows, tiles.
  static const radius = 14.0;

  /// Sheets and dialogs.
  static const sheetRadius = 24.0;

  static const font = 'Atkinson Hyperlegible Next';

  static ThemeData theme() {
    const scheme = ColorScheme.light(
      primary: ink,
      onPrimary: paper,
      secondary: ink,
      onSecondary: paper,
      secondaryContainer: Color(0xFFECEAE4),
      onSecondaryContainer: ink,
      tertiary: ink,
      surface: paper,
      onSurface: ink,
      onSurfaceVariant: graphite,
      surfaceContainerHigh: paper,
      surfaceContainerHighest: Color(0xFFECEAE4),
      outline: Color(0xFFB9B7B0),
      outlineVariant: line,
      error: error,
    );
    final big = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    const label = TextStyle(
      fontFamily: font,
      fontSize: 17,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.1,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: paper,
      splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      // Primary: ink with paper text (paper with ink text on the photo).
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: paper,
          disabledBackgroundColor: const Color(0xFFE4E2DC),
          disabledForegroundColor: const Color(0xFF8C8A84),
          minimumSize: const Size.fromHeight(56),
          shape: big,
          textStyle: label,
        ),
      ),
      // Secondary: an ink outline, same size and shape.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(56),
          side: const BorderSide(color: ink, width: 1.5),
          shape: big,
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          textStyle: label.copyWith(fontSize: 16),
        ),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: Colors.white,
        textColor: ink,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: ink),
      // One transition for every route (and the onboarding pages).
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeThroughPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeThroughPageTransitionsBuilder(),
        },
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(sheetRadius),
        ),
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

/// The app's one page transition: [child] fades in while it settles from
/// 96 %. Run in reverse it takes [child] out (as in an AnimatedSwitcher).
Widget fadeThrough(Animation<double> animation, Widget child) {
  final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
  return FadeTransition(
    opacity: curved,
    child: ScaleTransition(
      scale: Tween(begin: 0.96, end: 1.0).animate(curved),
      child: child,
    ),
  );
}

/// [fadeThrough] for routes: the new page fades in over the old one, so
/// going from the dark camera to a paper page never flashes.
class FadeThroughPageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeThroughPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => fadeThrough(animation, child);
}

/// Frosted dark glass behind [child], clipped to [shape].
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

/// A filled yellow dot: the word is saved.
class SavedDot extends StatelessWidget {
  const SavedDot({super.key, this.size = 7, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color ?? Lume.accent,
      shape: BoxShape.circle,
    ),
  );
}

/// A hollow ring: the word is due for review.
class DueRing extends StatelessWidget {
  const DueRing({super.key, this.size = 9, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color ?? Lume.accent, width: size * 0.2),
    ),
  );
}

/// "nomeo" with both o's drawn as focus rings: a ring around a dot, the
/// same mark the app puts on objects in the photo.
class Wordmark extends StatelessWidget {
  const Wordmark({
    super.key,
    this.size = 26,
    this.color = Lume.ink,
    this.ring = Lume.accent,
  });

  final double size;
  final Color color;

  /// The rings' colour: the yellow accent unless set.
  final Color ring;

  @override
  Widget build(BuildContext context) {
    final text = TextStyle(
      fontFamily: Lume.font,
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      height: 1,
      letterSpacing: 0.2,
    );
    final r = ring;
    Widget o() => Container(
      width: size * 0.62,
      height: size * 0.62,
      margin: EdgeInsets.symmetric(horizontal: size * 0.05),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: r, width: size * 0.09),
      ),
      alignment: Alignment.center,
      child: SavedDot(size: size * 0.14, color: r),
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
