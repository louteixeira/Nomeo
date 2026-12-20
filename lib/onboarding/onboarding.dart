import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';

import '../languages.dart';
import '../settings.dart';
import '../speech.dart';
import '../system.dart';
import '../ui/about_screen.dart';
import '../ui/label_overlay.dart';
import '../ui/theme.dart';
import 'sample_scene.dart';

/// First run: what Nomeo does, the reader's own language, the language to
/// learn, then why it needs the camera. [onDone] gets whether the camera was
/// allowed; both languages are already saved in [settings] by then.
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
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, animation) =>
              fadeThrough(animation, child),
          child: switch (_page) {
            0 => WelcomePage(
              key: const ValueKey(0),
              language: _welcomeLanguage,
              onNext: () => setState(() => _page = 1),
            ),
            1 => LanguagePage.speaks(
              key: const ValueKey(1),
              settings: widget.settings,
              phone: _phone,
              onNext: () => setState(() => _page = 2),
            ),
            2 => LanguagePage.learning(
              key: const ValueKey(2),
              settings: widget.settings,
              phone: _phone,
              onNext: () => setState(() => _page = 3),
            ),
            _ => CameraPage(
              key: const ValueKey(3),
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

/// The camera's language settings: "I'm learning…", a row for "I speak…"
/// and About. Pops with the language being learned, already set in
/// [settings] (as is the one spoken).
Future<Language?> showLanguagePage(BuildContext context, Settings settings) {
  return Navigator.of(context).push<Language>(
    MaterialPageRoute(builder: (_) => LanguageSettings(settings: settings)),
  );
}

class LanguageSettings extends StatefulWidget {
  const LanguageSettings({super.key, required this.settings, this.phone});

  final Settings settings;

  /// The phone's own language code; defaults to the system locale's.
  final String? phone;

  @override
  State<LanguageSettings> createState() => _LanguageSettingsState();
}

class _LanguageSettingsState extends State<LanguageSettings> {
  late final _phone = widget.phone ?? phoneLanguage();

  /// Rebuilds the learning list once "I speak…" changed.
  int _version = 0;

  Future<void> _changeSpeaks() async {
    final settings = widget.settings;
    final before = settings.speaks;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(),
          body: LanguagePage.speaks(
            settings: settings,
            phone: _phone,
            action: 'Done',
            topPadding: 0,
            onNext: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
    if (settings.speaks != before) {
      settings.save().catchError(
        (Object e) => debugPrint('NOMEO could not save settings: $e'),
      );
      setState(() => _version++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    return Scaffold(
      appBar: AppBar(),
      body: LanguagePage.learning(
        key: ValueKey(_version),
        settings: settings,
        phone: _phone,
        action: 'Done',
        topPadding: 0,
        examples: false,
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SettingRow(
              label: 'I speak',
              value: settings.mainLanguage(_phone).name,
              onTap: _changeSpeaks,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Lume.graphite,
                  textStyle: _buttonText.copyWith(fontSize: 15),
                ),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const AboutScreen()),
                ),
                child: const Text('About Nomeo'),
              ),
            ),
          ],
        ),
        onNext: () => Navigator.of(context).pop(settings.learning),
      ),
    );
  }
}

/// "I speak · Português ›": a hairline row that opens a setting's page.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label, value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Lume.radius),
        side: const BorderSide(color: Lume.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Lume.radius),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(color: Lume.graphite, fontSize: 16),
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    color: Lume.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: Lume.graphite),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _buttonText = TextStyle(
  fontFamily: Lume.font,
  fontSize: 17,
  fontWeight: FontWeight.w700,
);

/// 1. The sample photo, already labelled, says what the app does.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.language, required this.onNext});

  /// The language of the photo's stickers.
  final String language;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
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
              // Shade under the status bar only; the photo ends in a clean
              // edge on the paper, like a print.
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, 0.16],
                      colors: [Color(0x80000000), Color(0x00000000)],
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
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Wordmark(),
                const SizedBox(height: 20),
                const Text(
                  'Learn a language by looking around you',
                  style: TextStyle(
                    color: Lume.ink,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Point your camera at anything and see its name in the language you want to learn.',
                  style: TextStyle(color: Lume.graphite, fontSize: 16, height: 1.45),
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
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

/// 2. "I speak…" and 3. "I'm learning…": one big row per language. Picking
/// a language to learn checks for its voice; a missing voice shows a notice
/// but never blocks.
class LanguagePage extends StatefulWidget {
  /// The reader's own language, preset from the phone's; translations are
  /// shown in it. Every main language but the one being learned.
  LanguagePage.speaks({
    super.key,
    required this.settings,
    required String phone,
    required this.onNext,
    this.action = 'Continue',
    this.topPadding = 20,
  }) : title = 'I speak…',
       subtitle = 'Translations of your words appear in this language.',
       choices = [
         for (final l in mainLanguages)
           if (l.code != settings.language) l,
       ],
       initial = settings.mainLanguage(phone).code,
       speaks = true,
       examples = false,
       footer = null;

  /// The language to learn: every one Mirage speaks but the reader's own.
  LanguagePage.learning({
    super.key,
    required this.settings,
    required String phone,
    required this.onNext,
    this.action = 'Continue',
    this.topPadding = 20,
    this.examples = true,
    this.footer,
  }) : title = 'I’m learning…',
       subtitle = 'Change it any time from the camera screen.',
       choices = learnable(settings.mainLanguage(phone).code),
       initial = settings.language,
       speaks = false;

  final String title, subtitle;
  final List<Language> choices;

  /// The code picked when the page opens, if any.
  final String? initial;
  final Settings settings;

  /// Called once the pick is saved in [settings].
  final VoidCallback onNext;

  /// Sets [Settings.speaks] rather than [Settings.language], and skips the
  /// voice check.
  final bool speaks;

  /// The main button's label ("Continue", or "Done" from the camera).
  final String action;
  final double topPadding;

  /// Shows the cat's name on each row, tying the list to the welcome photo;
  /// only in onboarding.
  final bool examples;

  /// Under the list, above the button (the camera's settings rows).
  final Widget? footer;

  @override
  State<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends State<LanguagePage> {
  final _speech = Speech();
  late Language? _picked = widget.choices
      .where((l) => l.code == widget.initial)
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
    if (widget.speaks) return;
    final has = await _speech.hasVoice(l);
    if (mounted && _picked == l) setState(() => _voiceMissing = has == false);
  }

  void _continue() {
    if (widget.speaks) {
      widget.settings.speaks = _picked!.code;
    } else {
      widget.settings.language = _picked!.code;
    }
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    final footer = widget.footer;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, widget.topPadding, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                widget.title,
                style: const TextStyle(
                  color: Lume.ink,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                widget.subtitle,
                style: const TextStyle(
                  color: Lume.graphite,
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
                  if (footer != null) ...[const SizedBox(height: 8), footer],
                ],
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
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
    // Selected: an ink frame and a filled ring; the rest sit on a hairline.
    return Material(
      color: selected ? Colors.white : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Lume.radius),
        side: BorderSide(
          color: selected ? Lume.ink : Lume.line,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Lume.radius),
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
                          color: Lume.ink,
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
                // The cat's name, as plain ink: the row is the sticker.
                if (example)
                  Text(
                    sampleWord(language.code),
                    style: TextStyle(
                      color: selected ? Lume.ink : Lume.graphite,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(width: 16),
                _Radio(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The language row's mark: a hairline ring, or the focus ring (ring and
/// dot) when picked, the same mark as the wordmark's o.
class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: selected ? Lume.ink : const Color(0xFFB9B7B0),
        width: selected ? 2.2 : 1.5,
      ),
    ),
    alignment: Alignment.center,
    child: selected ? const SavedDot(size: 10, color: Lume.ink) : null,
  );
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
        borderRadius: BorderRadius.circular(Lume.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.volume_off_outlined,
                  color: Lume.ink,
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
                          color: Lume.ink,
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
                  foregroundColor: Lume.ink,
                  textStyle: const TextStyle(
                    fontFamily: Lume.font,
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
                    borderRadius: BorderRadius.circular(Lume.radius),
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
                color: Lume.ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                height: 1.2,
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
                    color: Lume.ink,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Photos never leave your phone. Everything is recognised on the device.',
                    style: TextStyle(
                      color: Lume.graphite,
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
              onPressed: onAllow,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Allow camera'),
            ),
            const SizedBox(height: 8),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: Lume.graphite,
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
    return ColoredBox(
      color: Lume.night,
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
                  decoration: const BoxDecoration(
                    color: Color(0x1FFFFFFF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.photo_library_outlined,
                    color: Colors.white,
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
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'The camera is off, but Nomeo can name what’s in any photo from your gallery.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Lume.dim, fontSize: 16, height: 1.4),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  backgroundColor: Lume.paper,
                  foregroundColor: Lume.ink,
                ),
                onPressed: onPickPhoto,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Pick a photo'),
              ),
              const SizedBox(height: 28),
              Text(
                'Want the camera back? Turn it on in Settings.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Lume.dim,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 2),
              Center(
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: System.openAppSettings,
                  child: const Text('Open settings'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
