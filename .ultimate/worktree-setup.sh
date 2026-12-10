# Run by Ultimate in each new worktree (coordinators, workers).
# ULTIMATE_SOURCE is the main checkout. Safe to repeat.
# Guard: refuse pushes to main from every checkout of this repository.
hooks="$(git rev-parse --git-common-dir)/hooks"
mkdir -p "$hooks"
cp .ultimate/hooks/pre-push "$hooks/pre-push"
chmod +x "$hooks/pre-push"
# Engine and model aren't in git: copy them from the main checkout, or fetch them.
if [ -f "$ULTIMATE_SOURCE/assets/mirage.cact" ] && [ ! -f assets/mirage.cact ]; then
  mkdir -p assets
  cp --reflink=auto "$ULTIMATE_SOURCE/assets/mirage.cact" assets/
fi
if [ -d "$ULTIMATE_SOURCE/native" ] && [ ! -d native ]; then
  cp -r --reflink=auto "$ULTIMATE_SOURCE/native" native
fi
dart run tool/fetch_binaries.dart
flutter pub get --offline || flutter pub get
