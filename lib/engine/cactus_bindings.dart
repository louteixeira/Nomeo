import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Raw dart:ffi bindings for the parts of Cactus `cactus.h` (release 4.2.2)
/// that Nomeo uses. Only the engine isolate should touch this file.
///
/// Header: native/android-arm64/cactus.h (identical for ios-arm64).
class CactusBindings {
  CactusBindings(DynamicLibrary lib)
      : load = lib.lookupFunction<
            Int Function(Pointer<UnsignedChar>, UnsignedLongLong),
            int Function(Pointer<UnsignedChar>, int)>('cactus_load'),
        models = lib.lookupFunction<Int Function(), int Function()>(
            'cactus_models'),
        lastError = lib.lookupFunction<Pointer<Utf8> Function(),
            Pointer<Utf8> Function()>('cactus_last_error'),
        describe = lib.lookupFunction<
            Int Function(Pointer<UnsignedChar>, Int, Int, Pointer<Utf8>,
                Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Int),
            int Function(Pointer<UnsignedChar>, int, int, Pointer<Utf8>,
                Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int)>(
          'cactus_describe',
        );

  /// Opens the native library for this platform.
  ///
  /// Android: libcactus.a is wrapped into libnomeo_cactus.so by
  /// android/app/src/main/cpp/CMakeLists.txt.
  /// iOS: libcactus.a is force-loaded into the app binary (ios/Flutter/Cactus.xcconfig).
  factory CactusBindings.open() {
    final lib = Platform.isAndroid
        ? DynamicLibrary.open('libnomeo_cactus.so')
        : DynamicLibrary.process();
    return CactusBindings(lib);
  }

  /// `int cactus_load(const unsigned char* cact, unsigned long long n)`:
  /// takes the whole .cact archive as bytes. Negative means error.
  final int Function(Pointer<UnsignedChar>, int) load;

  /// `int cactus_models(void)`: bitmask of loaded model kinds.
  final int Function() models;

  /// `const char* cactus_last_error(void)`.
  final Pointer<Utf8> Function() lastError;

  /// `int cactus_describe(rgb, width, height, options, language, keywords,
  /// out, out_capacity)`: packed RGB8 in, NUL-terminated JSON out.
  /// Negative means error.
  final int Function(Pointer<UnsignedChar>, int, int, Pointer<Utf8>,
      Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int) describe;

  static const int vision = 4; // CACTUS_VISION

  String lastErrorText() {
    final p = lastError();
    return p == nullptr ? 'unknown error' : p.toDartString();
  }
}
