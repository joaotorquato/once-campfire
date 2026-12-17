# Threads

Replies to a message live in a thread. Our fork (see `AGENTS.md`), not upstream.

## What shipped: side panel

- A reply is a `Message` with `parent_id` (one level only; the parent must be a root message of the same room). `replies_count` is a counter cache, and replying touches the parent so its cached fragment refreshes.
- Replies are **not** part of the room timeline (`room.messages.roots` is used by `RoomsController#show`, `MessagesController#index` and the refresh endpoint), mark nothing unread and push to nobody, except the people they @mention (only them, not everyone following the room), and are searchable.
- Hover a message → "Reply in thread" button (or click the "N replies" chip under it) → `GET /rooms/:room_id/messages/:message_id/thread` loads the panel into the `thread` turbo-frame (`Messages::ThreadsController`, `messages/threads/show`). A link to a reply (e.g. a search result) opens the room at its parent with the panel open.
- **The panel is a small room.** Replies are rendered with the room's own `messages/message` partial and managed by a second instance of the `messages` Stimulus controller (pending messages, scrolling, paging via `GET /rooms/:id/messages?parent_id=`, edit/delete/boost/reply menus, Up to edit your last reply). The composer (`messages/threads/_composer`) is a copy of `rooms/show/_composer` — rich text, attachments, voice notes (no search button: search is global and lives in the room composer) — posting `message[parent_id]` to `MessagesController#create` through the room's `composer` controller (`draftKey` keeps drafts per thread; `FileUploader` forwards `parent_id`). When `rooms/show/_composer` changes upstream, mirror it there.
- Isolation: Up/Esc/focus stay in the panel (`thread_controller.js`); Esc closes an open edit box first, then the panel. Boosts/edits/deletes/playable-video updates of a reply are published to `[parent, :thread]` (`Message#broadcast_streamables`), everything else about the room is untouched.
- **Resizable:** drag the left edge (or focus it and use ←/→); double-click resets. The width is stored in `localStorage` (`thread-width`) and applied as `--thread-width`. Full width on mobile.
- Server side: `MessagesController#create_reply` broadcasts the reply to the open panels and updates the chip (`thread_chip_message_<id>`) on the room stream.
- Code: `app/models/message.rb`, `messages/threads_controller.rb`, `views/messages/_thread_chip` + `views/messages/threads/`, `threads_helper.rb`, `controllers/thread_controller.js`, `stylesheets/threads.css`.

## Beyond the panel

- **Who is told about a reply:** the author of the message, everyone who replied, anyone @mentioned, and in a direct the other side, if they haven't turned the room's notifications off and aren't in the room. Not everyone who follows the whole room. A reply never marks the room unread. The push opens `?thread=ID`.
- **"New" on the chip:** participants see it while the thread holds replies from others they haven't opened. What was seen is kept in the browser (`thread_chip_controller.js`), so it isn't shared across devices; replies from before a browser first showed a chip count as seen.
- **In the address:** `/rooms/ID?thread=ID` opens the room with the panel. Opening pushes an entry, so Back closes it; reloading and sharing keep it. Going Forward again doesn't reopen it.
- **The panel follows its message:** an edit updates the copy at the top; deleting it replaces the panel with a notice (the replies go with it).
- **Search:** a reply says which thread it belongs to; the chip of a message with a thread opens its room with the panel.
- **Streams** of a thread and of a room's voice presence are authorized by membership like the room's messages (`RoomMessagesChannel`).
- **Bots:** the webhook payload of a reply has `message.parent_id`, and the bot's answer goes into that thread. A bot posts into a thread with `?parent_id=` on its messages URL and reads one the same way. `X-Total-Count` and the next page count the timeline only.
- **Import:** replies in a Slack thread (`thread_ts`) and messages of a Discord thread become replies in the thread of the message they hang from. A Discord reply (not a thread) is still a quote.

Not done: drag-and-drop of files onto the panel, typing indicators in threads, "seen" shared across devices, going Forward to reopen the panel.

## Saved variant: "Thread room" (not built)

Discussed and prototyped on the live UI; parked in case we want it later.

**Idea:** a thread is its own "sub-room" screen instead of a side panel.

- Clicking the chip / "Thread" replaces the message area with the thread: the nav pill becomes `All Talk › thread`, a sticky `← Back to All Talk` row sits under the nav, then the original message pinned in a grey box, a `N replies` separator and the replies as normal `.message` rows.
- **No second composer.** The room's real composer (bottom bar) stays and, while a thread is open, sends to the thread. The prototype did this by intercepting, in the capture phase, the click on `button[name=send]` and Enter (without Shift) in `[data-composer-target="text"]`: read the editor's `.value`, strip to text, post it as a reply, clear the editor with `editor.value = ""`, `preventDefault()` + `stopImmediatePropagation()` so the room message isn't sent. A real implementation would instead make `composer_controller.js` post `parent_id` when a `data-thread-id` is set on the composer, and swap the room timeline for the thread frame.
- Sidebar: a "Threads in <room>" list under the room (`↳ first 24 chars… N`) to jump between threads; clicking one opens it. The prototype could not find the sidebar frame, so this was never seen working.
- Navigation: `← Back` / clicking the room name returns to the timeline.

Cost: replaces the timeline (you lose sight of the main chat), more navigation, and the composer needs a "where am I posting" mode. Wins when threads become long-lived topics.

Prototype CSS worth reusing (tokens are the app's own):

```css
.tp-top { position: sticky; inset-block-start: var(--navbar-height); background: var(--color-bg); z-index: 3; padding-block: .6em }
.tp-pin { margin: .8em 1.2em; padding: .7em .9em; background: var(--color-border); border-radius: .7em }
.tp-sep { display: flex; align-items: center; gap: .8em; color: var(--color-text-subtle); font-size: .8em }
.tp-sep::before, .tp-sep::after { content: ""; flex: 1; border-top: 1px solid var(--color-border-dark) }
```

Other variants explored and dropped: inline expansion under the message (rail on the left), and flat "quoted reply" in the timeline with a "Replying to…" bar above the composer.
