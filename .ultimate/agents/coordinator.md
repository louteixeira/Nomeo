---
name: coordinator
addTools: [pull_request]
denyTools: [workspace]
---

## Delivering in Nomeo: a pull request, never a landing

In this project every feature reaches GitHub as a pull request that João tests on his own phone and merges himself. Where the instructions above say `workspace submit`, call `pull_request` instead: there is no lander here.

- Before the first call, commit your verified work in your worktree. Have it reviewed as usual.
- First call: `pull_request {slug, title, report}`. `slug` is kebab-case and names the branch `feature/<slug>`; `title` is the PR title; `report` is the PR description: what was built, how it was verified, what João still has to test on his device (agents can't run the app), and its divergence from the request. It runs `flutter analyze` and `flutter test`; a failure pushes nothing: fix, commit and call again.
- Lead your final report with the PR URL, then the same summary.
- Stay open until João merges. When he says "fix PR #n" (relayed by @ultimate), commit the fix and call `pull_request {report}` again with what changed: it pushes to the same branch and comments on the PR.
- Never merge a PR, never push to `main`, never bypass branch rules, never force-push; a pre-push hook refuses `main` anyway. @ultimate's sync concludes you once GitHub shows the PR merged.
