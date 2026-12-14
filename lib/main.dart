import 'package:flutter/services.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import 'engine/mirage_engine.dart';
import 'onboarding/onboarding.dart';
import 'settings.dart';
import 'ui/camera_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // The system photo picker needs no storage permission.
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;
  // Mirage loads in the background from launch; the camera screen waits for
  // it only when a photo needs labels.
  final mirage = _loadMirage()..ignore();
  final settings = await Settings.load();
  runApp(NomeoApp(settings: settings, mirage: mirage));
}

Future<MirageEngine> _loadMirage() async {
  try {
    return await MirageEngine.start(
      await rootBundle.load('assets/mirage.cact'),
    );
  } catch (e) {
    throw MirageException('Mirage failed to load: $e');
  }
}

/// Shows the first-run screens until they are done, then the camera.
class NomeoApp extends StatefulWidget {
  const NomeoApp({super.key, required this.settings, required this.mirage});

  final Settings settings;
  final Future<MirageEngine> mirage;

  @override
  State<NomeoApp> createState() => _NomeoAppState();
}

class _NomeoAppState extends State<NomeoApp> {
  late bool _onboarding = !widget.settings.onboarded;

  /// Whether the camera starts by itself: not after "Not now".
  bool _cameraOn = true;

  void _replay() {
    final s = widget.settings
      ..onboarded = false
      ..tipsDone = false;
    s.save().catchError(
      (Object e) => debugPrint('NOMEO could not save settings: $e'),
    );
    setState(() => _onboarding = true);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nomeo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF10B981),
        useMaterial3: true,
      ),
      home: _onboarding
          ? Onboarding(
              settings: widget.settings,
              onDone: (allowed) => setState(() {
                _onboarding = false;
                _cameraOn = allowed;
              }),
            )
          : CameraScreen(
              settings: widget.settings,
              engine: widget.mirage,
              startCamera: _cameraOn,
              onReplayOnboarding: _replay,
            ),
    );
  }
}
