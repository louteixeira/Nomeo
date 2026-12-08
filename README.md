# Nomeo

Point your phone's camera at things and see them labelled in the language you're learning. Tap a label to hear it. Runs fully on-device with the [Mirage](https://huggingface.co/Cactus-Compute/mirage) vision model and the [Cactus](https://github.com/cactus-compute/cactus) engine.

Languages: German, French, Spanish, Italian, Dutch, Polish, English.

## Getting started

Requires Flutter (stable) and a real arm64 Android phone. Emulators can't run Cactus.

```sh
flutter pub get
dart run tool/fetch_binaries.dart   # engine + model, not kept in git
flutter run
```

iOS needs a Mac with Xcode and a real iPhone. The iOS build hasn't been tested yet.

## Project structure

| Path | Contents |
| --- | --- |
| `lib/ui/` | Camera screen, labels, language picker, debug sheet |
| `lib/engine/` | Cactus bindings, background model runner, result parsing |
| `tool/fetch_binaries.dart` | Downloads the engine and model, checked by sha256 |
| `native/` | Cactus engine for Android and iOS (fetched, not in git) |
| `android/app/src/main/cpp/` | Links the engine into the Android app |

## Upgrading Cactus

Update the version, revision and checksums in `tool/fetch_binaries.dart` from the new release's `manifest.json` on Hugging Face, then run the script.

## Debugging

Tap the timing line at the bottom of the camera screen. It shows each detected object, Mirage's raw output, and editable model options.

## License

Nomeo is licensed under [Apache-2.0](LICENSE).

The [Cactus](https://github.com/cactus-compute/cactus) engine and the [Mirage](https://huggingface.co/Cactus-Compute/mirage) model are by Cactus Compute, also under Apache-2.0. They aren't included in this repository; `tool/fetch_binaries.dart` downloads them from Hugging Face.
