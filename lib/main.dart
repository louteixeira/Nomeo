import 'package:flutter/services.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';

import 'engine/mirage_engine.dart';
import 'ui/camera_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // The system photo picker needs no storage permission.
  final picker = ImagePickerPlatform.instance;
  if (picker is ImagePickerAndroid) picker.useAndroidPhotoPicker = true;
  runApp(const NomeoApp());
}

class NomeoApp extends StatelessWidget {
  const NomeoApp({super.key});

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
      home: const StartupScreen(),
    );
  }
}

/// Starts Mirage, then opens the camera.
/// If Mirage fails to load, the camera still opens and the debug line
/// shows why, so the rest of the app can be tried.
class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key});

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    MirageEngine? engine;
    String? engineError;
    try {
      final model = await rootBundle.load('assets/mirage.cact');
      engine = await MirageEngine.start(model);
    } catch (e) {
      engineError = 'Mirage failed to load: $e';
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => CameraScreen(
        engine: engine,
        engineError: engineError,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Nomeo', style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            const Text('Loading Mirage…'),
          ],
        ),
      ),
    );
  }
}
