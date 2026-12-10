# Ultimate setup for Nomeo

Every feature reaches GitHub as a pull request that João tests on his own phone and merges himself. Agents never merge, never push `main` and never bypass the branch rules.

- `extensions/pull-requests/`: the `pull_request` tool coordinators finish with (checks, push to `feature/<slug>`, `gh pr create`), its card, and the `sync` action that fast-forwards local `main` after a merge and concludes the merged PR's coordinator.
- `agents/coordinator.md`: coordinators finish with `pull_request` instead of `workspace submit` (the `workspace` tool is removed) and stay open until merged. `agents/ultimate.md`: @ultimate runs the sync before starting a branch and when João says he merged.
- `hooks/pre-push`: refuses any push to `main`. `worktree-setup.sh` installs it into the repository's hooks (shared by every worktree and the main checkout).
- `worktree-setup.sh`: each new worktree also copies the engine and model from the main checkout (`tool/fetch_binaries.dart` downloads them if they're missing), then runs `flutter pub get`.
- `settings.json`: only the worktree setup; there is no lander.

Flutter (stable) lives in `~/flutter`, linked into `~/.local/bin`. On-device testing needs a real arm64 Android phone.
