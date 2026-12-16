# Threads

Replies to a message live in a thread. Our fork (see `AGENTS.md`), not upstream.

## What shipped: side panel

- A reply is a `Message` with `parent_id` (one level only; the parent must be a root message of the same room). `replies_count` is a counter cache, and replying touches the parent so its cached fragment refreshes.
- Replies are **not** part of the room timeline (`room.messages.roots` is used by `RoomsController#show`, `MessagesController#index` and the refresh endpoint), send no unread/push, but are searchable.
- Hover a message → "Reply in thread" button (or click the "N replies" chip under it) → `GET /rooms/:room_id/messages/:message_id/thread` loads the panel into the `thread` turbo-frame (`Messages::ThreadsController`, `messages/threads/show`). The panel covers the room list column (full width on mobile); Esc or ✕ closes it.
- Posting: the panel's own textarea (Enter sends, Shift+Enter = newline) posts `message[plain_body]` + `message[parent_id]` to `MessagesController#create`, which stores it as escaped paragraphs and broadcasts the reply to `[parent, :thread]` (live in every open panel) and replaces the chip (`thread_chip_message_<id>`) on the room stream.
- Code: `app/models/message.rb`, `messages/threads_controller.rb`, `views/messages/_thread_chip` + `views/messages/threads/`, `controllers/thread_controller.js`, `stylesheets/threads.css`.

Not done: editing/deleting a reply, notifying thread participants, last-reply time / avatars on the chip, rich text (Lexxy) in the panel composer.

## Saved variant: "Thread-sala" (not built)

Discussed and prototyped on the live UI; parked in case we want it later.

**Idea:** a thread is its own "sub-room" screen instead of a side panel.

- Clicking the chip / "Thread" replaces the message area with the thread: the nav pill becomes `All Talk › thread`, a sticky `← Voltar para All Talk` row sits under the nav, then the original message pinned in a grey box, a `N replies` separator and the replies as normal `.message` rows.
- **No second composer.** The room's real composer (bottom bar) stays and, while a thread is open, sends to the thread. The prototype did this by intercepting, in the capture phase, the click on `button[name=send]` and Enter (without Shift) in `[data-composer-target="text"]`: read the editor's `.value`, strip to text, post it as a reply, clear the editor with `editor.value = ""`, `preventDefault()` + `stopImmediatePropagation()` so the room message isn't sent. A real implementation would instead make `composer_controller.js` post `parent_id` when a `data-thread-id` is set on the composer, and swap the room timeline for the thread frame.
- Sidebar: a "Threads in <room>" list under the room (`↳ first 24 chars… N`) to jump between threads; clicking one opens it. The prototype could not find the sidebar frame, so this was never seen working.
- Navigation: `← Voltar` / clicking the room name returns to the timeline.

Cost: replaces the timeline (you lose sight of the main chat), more navigation, and the composer needs a "where am I posting" mode. Wins when threads become long-lived topics.

Prototype CSS worth reusing (tokens are the app's own):

```css
.tp-top { position: sticky; inset-block-start: var(--navbar-height); background: var(--color-bg); z-index: 3; padding-block: .6em }
.tp-pin { margin: .8em 1.2em; padding: .7em .9em; background: var(--color-border); border-radius: .7em }
.tp-sep { display: flex; align-items: center; gap: .8em; color: var(--color-text-subtle); font-size: .8em }
.tp-sep::before, .tp-sep::after { content: ""; flex: 1; border-top: 1px solid var(--color-border-dark) }
```

Other variants explored and dropped: inline expansion under the message (rail on the left), and flat "quoted reply" in the timeline with a "Replying to…" bar above the composer.
