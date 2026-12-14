import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';

import '../languages.dart';
import '../settings.dart';
import '../speech.dart';
import '../system.dart';
import '../ui/label_overlay.dart';
import 'sample_scene.dart';

/// First run: what Nomeo does, the language to learn, then why it needs the
/// camera. [onDone] gets whether the camera was allowed; the language is
/// already saved in [settings] by then.
class Onboarding extends StatefulWidget {
  const Onboarding({
    super.key,
    required this.settings,
    required this.onDone,
    this.phoneLanguage,
  });

  final Settings settings;
  final ValueChanged<bool> onDone;

  /// The phone's own language code; defaults to the system locale's.
  final String? phoneLanguage;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int _page = 0;

  late final _phone = widget.phoneLanguage ?? phoneLanguage();

  /// The welcome photo's stickers: French, unless that's the phone's language.
  String get _welcomeLanguage => _phone == 'fr' ? 'es' : 'fr';

  void _finish(bool allowCamera) {
    widget.settings.onboarded = true;
    widget.settings.save().catchError((Object e) {
      debugPrint('NOMEO could not save settings: $e');
    });
    widget.onDone(allowCamera);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _page--);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: switch (_page) {
            0 => WelcomePage(
              key: const ValueKey(0),
              language: _welcomeLanguage,
              onNext: () => setState(() => _page = 1),
            ),
            1 => LanguagePage(
              key: const ValueKey(1),
              choices: learnable(_phone),
              settings: widget.settings,
              onNext: () => setState(() => _page = 2),
            ),
            _ => CameraPage(
              key: const ValueKey(2),
              language: widget.settings.learning.code,
              onAllow: () => _finish(true),
              onNotNow: () => _finish(false),
            ),
          },
        ),
      ),
    );
  }
}

/// The phone's own language code (`pt`, `de`…).
String phoneLanguage() => PlatformDispatcher.instance.locale.languageCode;

/// "I'm learning…" on its own page, to change the language after
/// onboarding. Pops with the picked language, already set in [settings].
Future<Language?> showLanguagePage(BuildContext context, Settings settings) {
  return Navigator.of(context).push<Language>(
    MaterialPageRoute(
      builder: (context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: LanguagePage(
          choices: learnable(phoneLanguage()),
          settings: settings,
          action: 'Done',
          topPadding: 0,
          examples: false,
          onNext: () => Navigator.of(context).pop(settings.learning),
        ),
      ),
    ),
  );
}

const _buttonText = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w600,
  letterSpacing: 0.1,
);
const _ink = Color(0xFF111827);

ButtonStyle _bigButton() => FilledButton.styleFrom(
  minimumSize: const Size.fromHeight(56),
  textStyle: _buttonText,
);

/// 1. The sample photo, already labelled, says what the app does.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.language, required this.onNext});

  /// The language of the photo's stickers.
  final String language;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The photo takes whatever the words and the button leave.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(sampleAsset, fit: BoxFit.cover),
              LabelOverlay(
                labels: sampleObjects(language),
                frameSize: sampleFrame,
                selected: null,
                onTap: (_) {},
              ),
              // Fade the photo into the page.
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, 0.18, 0.78, 1],
                      colors: [
                        Color(0x99000000),
                        Color(0x00000000),
                        Color(0x00000000),
                        Colors.black,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 4, 28, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nomeo',
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Learn a language by looking around you',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Point your camera at anything and see its name in the language you want to learn.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 48),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: _bigButton(),
                    onPressed: onNext,
                    child: const Text('Get started'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 2. "I'm learning…": one big row per language with the cat's name in it.
/// Picking one checks for its voice; a missing voice shows a notice but
/// never blocks.
class LanguagePage extends StatefulWidget {
  const LanguagePage({
    super.key,
    required this.choices,
    required this.settings,
    required this.onNext,
    this.action = 'Continue',
    this.topPadding = 20,
    this.examples = true,
  });

  final List<Language> choices;
  final Settings settings;
  final VoidCallback onNext;

  /// The main button's label ("Continue", or "Done" from the camera).
  final String action;
  final double topPadding;

  /// Shows the cat's name on each row, tying the list to the welcome photo;
  /// only in onboarding.
  final bool examples;

  @override
  State<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends State<LanguagePage> {
  final _speech = Speech();
  late Language? _picked = widget.choices
      .where((l) => l.code == widget.settings.language)
      .firstOrNull;
  bool _voiceMissing = false;

  @override
  void initState() {
    super.initState();
    if (_picked case final l?) _checkVoice(l);
  }

  void _pick(Language l) {
    setState(() {
      _picked = l;
      _voiceMissing = false;
    });
    _checkVoice(l);
  }

  Future<void> _checkVoice(Language l) async {
    final has = await _speech.hasVoice(l);
    if (mounted && _picked == l) setState(() => _voiceMissing = has == false);
  }

  void _continue() {
    widget.settings.language = _picked!.code;
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, widget.topPadding, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'I’m learning…',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Change it any time from the camera screen.',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (final l in widget.choices) ...[
                    _LanguageRow(
                      l,
                      example: widget.examples,
                      selected: l == picked,
                      onTap: () => _pick(l),
                    ),
                    if (l == picked && _voiceMissing) ...[
                      const SizedBox(height: 8),
                      _VoiceNotice(l.english),
                    ],
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: _bigButton(),
              onPressed: picked == null ? null : _continue,
              child: Text(
                _voiceMissing ? '${widget.action} anyway' : widget.action,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow(
    this.language, {
    required this.example,
    required this.selected,
    required this.onTap,
  });

  final Language language;
  final bool example;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                      Text(
                        language.english,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 14,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                // The cat's name, drawn as a Nomeo sticker.
                if (example)
                  DecoratedBox(
                    decoration: const ShapeDecoration(
                      color: Colors.white,
                      shape: StadiumBorder(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      child: Text(
                        sampleWord(language.code),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 14),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? scheme.primary : scheme.outline,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceNotice extends StatelessWidget {
  const _VoiceNotice(this.language);

  /// The language's English name.
  final String language;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.volume_off_outlined,
                  color: scheme.tertiary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No $language voice on this phone yet',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Words will appear but can’t be spoken. It’s a free download from Android.',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 14,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: System.installVoice,
                icon: const Icon(Icons.download_rounded, size: 20),
                label: const Text('Install voice'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3. Why the camera, before Android asks. "Allow camera" starts it, which
/// shows the system prompt.
class CameraPage extends StatelessWidget {
  const CameraPage({
    super.key,
    required this.language,
    required this.onAllow,
    required this.onNotNow,
  });

  /// The language of the sticker on the picture.
  final String language;
  final VoidCallback onAllow, onNotNow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 36, 28, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A viewfinder: the photo in a rounded frame with one sticker.
            // It shrinks on short screens.
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 290),
                child: AspectRatio(
                  aspectRatio: 240 / 290,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Transform.scale(
                          scale: 1.7,
                          alignment: const Alignment(0.05, 0.2),
                          child: Image.asset(sampleAsset, fit: BoxFit.cover),
                        ),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 30),
                            child: WordSticker(
                              name: sampleWord(language),
                              selected: false,
                              onTap: () {},
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.all(18),
                          child: CustomPaint(painter: _Brackets()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 40),
            const Text(
              'Nomeo needs your camera to name what you see',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                height: 1.2,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Photos never leave your phone. Everything is recognised on the device.',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            const SizedBox(height: 24),
            FilledButton.icon(
              style: _bigButton(),
              onPressed: onAllow,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Allow camera'),
            ),
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: Colors.white70,
                textStyle: _buttonText.copyWith(fontSize: 16),
              ),
              onPressed: onNotNow,
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Four white corner marks, like a camera's focus frame.
class _Brackets extends CustomPainter {
  const _Brackets();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    const l = 26.0;
    for (final (x, y, dx, dy) in [
      (0.0, 0.0, 1.0, 1.0),
      (s.width, 0.0, -1.0, 1.0),
      (0.0, s.height, 1.0, -1.0),
      (s.width, s.height, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + dy * l)
          ..lineTo(x, y)
          ..lineTo(x + dx * l, y),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_Brackets old) => false;
}

/// Shown in place of the camera when it is off (refused, or "Not now"):
/// the gallery is the way forward.
class CameraOffPanel extends StatelessWidget {
  const CameraOffPanel({super.key, required this.onPickPhoto});

  final VoidCallback onPickPhoto;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: const Color(0xFF0B0F0D),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 80, 32, 160),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.photo_library_outlined,
                    color: scheme.primary,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Use a photo instead',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'The camera is off, but Nomeo can name what’s in any photo from your gallery.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  textStyle: _buttonText.copyWith(fontSize: 16),
                ),
                onPressed: onPickPhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Pick a photo'),
              ),
              const SizedBox(height: 28),
              Text(
                'Want the camera back? Turn it on in Settings.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 2),
              const Center(
                child: TextButton(
                  onPressed: System.openAppSettings,
                  child: Text('Open settings'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
