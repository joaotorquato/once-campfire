# Agent Guidelines

## Releasing

Release from `main` with `bin/release <version>`. Then update the version and changelog on once.com: read `AGENTS.md` in the [basecamp/once.com](https://github.com/basecamp/once.com) repo before making changes there.

## How we run this fork

This is a **personal fork** (`joaotorquato/once-campfire`) of `basecamp/once-campfire`. It is not a contribution to upstream.

- **Everything is in English** (UI copy, code, comments, docs, commit messages, PR text), even when the user talks to you in another language. Only upstream's own multilingual strings (`TranslationsHelper`) stay as they are.
- **Never open PRs, issues or pushes against `basecamp/once-campfire`.** `origin` is the fork, `upstream` is the original (fetch only). `gh` default repo is set to the fork; PRs always target the fork's `custom`.
- **Stay current with upstream, own work on top.** Branch layout and sync steps are in "Branch strategy" below (`main` mirrors upstream; our work lives on `custom`).
- **Keep our diff small and additive** so upstream merges stay painless: prefer new files (`voice_*`, `lib/voice/`, `voice.css`) over rewriting upstream ones; touch upstream files only for hooks (layout, room nav, importmap). Don't reformat or refactor upstream code.
- Resolve upstream conflicts in favor of upstream, then re-apply our hook.

## Branch strategy

```
upstream/main ──► main (mirror of upstream, fast-forward only)
                    └─► custom (main + all our work; the branch we run and develop on)
                          └─► feat/*  (e.g. voice-rooms)
```

- **`main` is a pure mirror of `upstream/main`.** Never commit to it. Update with `git fetch upstream && git switch main && git merge --ff-only upstream/main`.
- **`custom` is our main branch.** All finished work lands here; PRs on the fork target `custom`, not `main`.
- **New work:** `git switch -c feat/<name> custom`. **Always land it with a squash merge** (`git merge --squash`), then delete the branch (`git branch -D`, since squash leaves it looking unmerged). `custom` stays linear, one commit per feature.
- **Squash commit message:** after the title, start with a **"Business decisions"** section (what the feature does and the product choices behind it, including what was deliberately left out), then **"Where we touch upstream files"** (file by file, with the hook to re-apply). This is what we read when upstream conflicts with us. Keep long-form notes in `docs/<feature>.md` (see `docs/threads.md`).
- **Syncing upstream** (whenever upstream changes): update `main` as above, then `git switch custom && git rebase main`, then `git push --force-with-lease origin custom`. Rebase any open `feat/*` onto `custom` afterwards. Take a backup first for big syncs: `git branch backup-pre-rebase`.
- `git config rerere.enabled true` so repeated conflict resolutions are remembered.
- Never push to or open PRs against `upstream` (see above).

## Threads (our feature)

Reply to a message in a side panel; replies are `Message`s with a `parent_id`, kept out of the room timeline. Decisions, upstream touch points and the parked "thread-as-room" variant: `docs/threads.md` and the squash commit message.

## Voice rooms (our feature)

Per-room voice calls with screen sharing, Discord-style: the call persists while navigating between rooms (Dock UI in a `data-turbo-permanent` element in the layout). Audio only by default; watching a screen share is opt-in (its tracks are only subscribed while watched), with full screen. The sidebar shows who is in each room's call (rooms with a call rise to the top as a green card) with a voice button next to each room (revealed on hover, always visible for active calls and on touch).

- **Media:** a [LiveKit](https://livekit.io) server (SFU + embedded TURN) runs next to the app: `compose.yml` starts Campfire + LiveKit together; `compose.dev.yml` starts only LiveKit for development on the host. Config via `LIVEKIT_URL` (what browsers use), `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`, optional `LIVEKIT_INTERNAL_URL`. Development defaults live in `app/models/voice.rb`; without config in production the voice UI is hidden.
- **Server:** `Voice` (tokens, server API, webhook check), `Rooms::VoicesController` (join token, members only), `Voice::WebhooksController` (LiveKit events → sidebar), `Voice::Presence` + `Voice::PresencesController` (who is in which room; live via the per-room `:voice` Turbo stream).
- **Client:** `models/voice_call.js` (singleton engine on `livekit-client`, vendored in `vendor/javascript/livekit-client.js`, served as `.js` because Propshaft has no MIME type for `.mjs`), `controllers/voice_ui_controller.js` + `lib/voice/` (Dock), `voice_join_controller.js`, `voice.css`.
- **Run locally:** `docker compose -f compose.dev.yml up -d`, then `PORT=3100 DYLD_FALLBACK_LIBRARY_PATH=/opt/homebrew/lib bin/rails s -p 3100 -b 0.0.0.0` (needs `brew install vips`, Redis; `0.0.0.0` so the LiveKit container can reach the webhook).
- System tests drive the call UI against a fake livekit-client (`test/javascript/livekit_client_fake.js`, swapped in by `config/importmap.rb` in the test env). The server removes people from a call when they lose the room (`Voice::RemoveUserJob`). Verified with two browser tabs against a real LiveKit (join, screen share, watch, presence). Not verified: TURN from outside the LAN, and the production `compose.yml` build.
