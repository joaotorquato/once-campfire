import { esc, I, avatar, label, mutedBadge, controls, watchingList, attachVideos } from "lib/voice/shared"

// Variant 1 — "Dock": a Discord-style connection card pinned above the sidebar footer.
export default {
  cls: "vdock",
  render(call, el) {
    const notice = call.notice ? `
      <div class="vd-notice" role="alert">
        <span>${esc(call.notice)}</span>
        <button class="vbtn vbtn--glass" data-act="dismiss" aria-label="Dismiss" title="Dismiss">${I.close}</button>
      </div>` : ""
    if (!call.joined) return void (el.innerHTML = notice)

    const watching = watchingList(call)
    const state = call.reconnecting ? "Reconnecting…" : call.connecting ? "Connecting…" : "Voice connected"
    el.innerHTML = `
      ${notice}
      <header class="vd-head">
        <span class="vd-live ${call.reconnecting ? "is-reconnecting" : ""}"></span>
        <div class="vd-title"><strong role="status" data-voice-state>${state}</strong><small>${esc(call.roomName)}</small></div>
        <button class="vbtn vbtn--danger" data-act="leave" aria-label="Disconnect" title="Disconnect">${I.leave}</button>
      </header>
      ${watching.map(p => `
        <div class="vd-stream" data-fs="${esc(p.id)}">
          <div data-slot="${esc(p.id)}"></div>
          <span class="vd-tag">${esc(label(p))}</span>
          <div class="vd-tools">
            <button class="vbtn vbtn--glass" data-act="fs:${esc(p.id)}" title="Full screen">${I.expand}</button>
            <button class="vbtn vbtn--glass" data-act="unwatch:${esc(p.id)}" title="Stop watching">${I.close}</button>
          </div>
        </div>`).join("")}
      <ul class="vd-people">
        ${call.participants.map(p => `
          <li>
            ${avatar(p)}
            <span class="vd-name">${esc(label(p))}</span>
            ${mutedBadge(p)}
            ${p.screen && !p.self && !call.watching.has(p.id) ? `<button class="vpill" data-act="watch:${esc(p.id)}">${I.play}Watch</button>` : ""}
            ${p.screen && p.self ? `<span class="vpill vpill--live">Sharing</span>` : ""}
          </li>`).join("")}
      </ul>
      <footer class="vd-foot">${controls(call, { leave: false })}</footer>`
    attachVideos(call, el)
  }
}
