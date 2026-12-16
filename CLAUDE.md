@AGENTS.md

## Branch strategy (overrides the branch notes in AGENTS.md)

```
upstream/main ──► main (mirror of upstream, fast-forward only)
                    └─► custom (main + all our work; the branch we run and develop on)
                          └─► feat/*  (e.g. voice-rooms)
```

- **`main` is a pure mirror of `upstream/main`.** Never commit to it. Update with `git fetch upstream && git switch main && git merge --ff-only upstream/main`.
- **`custom` is our main branch.** All finished work lands here; PRs on the fork target `custom`, not `main`.
- **New work:** `git switch -c feat/<name> custom`. Land it with `git merge --squash` (or `--ff-only`) so `custom` stays linear.
- **Syncing upstream** (whenever upstream changes): update `main` as above, then `git switch custom && git rebase main`, then `git push --force-with-lease origin custom`. Rebase any open `feat/*` onto `custom` afterwards. Take a backup first for big syncs: `git branch backup-pre-rebase`.
- `git config rerere.enabled true` so repeated conflict resolutions are remembered.
- Never push to or open PRs against `upstream` (see AGENTS.md).
