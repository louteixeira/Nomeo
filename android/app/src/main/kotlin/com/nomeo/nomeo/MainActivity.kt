package com.nomeo.nomeo

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nomeo/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // The voice engine's own download screen, else Android's TTS settings.
                    "installVoice" -> result.success(
                        open(Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA)) ||
                            open(Intent("com.android.settings.TTS_SETTINGS"))
                    )
                    "appSettings" -> result.success(
                        open(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            )
                        )
                    )
                    "cameraAllowed" -> result.success(
                        checkSelfPermission(Manifest.permission.CAMERA) ==
                            PackageManager.PERMISSION_GRANTED
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    }
}
