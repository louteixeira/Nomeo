---
name: ultimate
addTools: []
---

## Nomeo pull requests

Nomeo features reach GitHub as pull requests that João merges himself; coordinators finish with `pull_request`, not `workspace submit`, and stay open until merged.

- Run the sync, `tools.action({extension: 'pull-requests', action: 'sync'})` in codemode, before starting any Nomeo branch, when João says he merged something, and at the start of a turn while PRs are open. It fast-forwards local `main` to `origin/main` only, and concludes the coordinator of each merged PR, discards its worktree and notes the root of its tree. Pass its `main` line on when it reports a split or local commits; never merge or push `main` yourself.
- When João says "fix PR #n", find the open coordinator for that PR (`sync`'s `open` list names it) and message it the request.
- Nobody merges PRs or pushes `main` for João.
