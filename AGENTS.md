# Agent Guidelines

## Releasing

Release from `main` with `bin/release <version>`. Then update the version and changelog on once.com: read `AGENTS.md` in the [basecamp/once.com](https://github.com/basecamp/once.com) repo before making changes there.

## How we run this fork

This is a **personal fork** (`joaotorquato/once-campfire`) of `basecamp/once-campfire`. It is not a contribution to upstream.

- **Never open PRs, issues or pushes against `basecamp/once-campfire`.** `origin` is the fork, `upstream` is the original (fetch only). `gh` default repo is set to the fork; PRs always target the fork's `main`.
- **Stay current with upstream, own work on top.** Our changes live in feature branches (e.g. `voice-rooms`) merged into the fork's `main`. Keep `main` synced with upstream regularly:
  `git fetch upstream && git checkout main && git merge upstream/main && git push origin main` (merge, not rebase, so `main` history stays shareable), then merge or rebase feature branches onto it.
- **Keep our diff small and additive** so upstream merges stay painless: prefer new files (`voice_*`, `lib/voice/`, `voice.css`) over rewriting upstream ones; touch upstream files only for hooks (layout, room nav, importmap). Don't reformat or refactor upstream code.
- Resolve upstream conflicts in favor of upstream, then re-apply our hook.

## Voice rooms (our feature)

Per-room voice calls with screen sharing, Discord-style: the call persists while navigating between rooms (Dock UI in a `data-turbo-permanent` element in the layout). Audio only by default; watching a stream is opt-in, with full screen.

- Signaling: `app/channels/voice_channel.rb` (ActionCable relay). Media is WebRTC mesh P2P (fine up to ~6 people; an SFU such as LiveKit would be needed beyond that). STUN only, no TURN.
- Client: `app/javascript/models/voice_call.js` (singleton engine), `controllers/voice_ui_controller.js` + `lib/voice/` (Dock view), `controllers/voice_join_controller.js` (room nav button), `assets/stylesheets/voice.css`.
- Run locally on a non-3000 port: `PORT=3100 DYLD_FALLBACK_LIBRARY_PATH=/opt/homebrew/lib bin/rails s -p 3100` (needs `brew install vips`, Redis running).
- Not yet verified with a real two-browser call (automated Chrome could not establish WebRTC).
