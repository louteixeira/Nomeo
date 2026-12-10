# Ultimate setup for Nomeo

- `settings.json`: the lander runs `flutter analyze` and `flutter test` before merging into main. It then pushes main to origin (GitHub `louteixeira/Nomeo`).
- `worktree-setup.sh`: each new worktree copies the engine and model from the main checkout (`tool/fetch_binaries.dart` downloads them if they're missing), then runs `flutter pub get`.

Flutter (stable) lives in `~/flutter`, linked into `~/.local/bin`. On-device testing needs a real arm64 Android phone.
