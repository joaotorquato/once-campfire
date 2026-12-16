import { esc, I, avatar, label, mutedBadge, controls, watchingList, attachVideos } from "prototypes/voice/shared"

// Variant 1 — "Dock": a Discord-style connection card pinned above the sidebar footer.
export default {
  cls: "vdock",
  render(call, el) {
    const watching = watchingList(call)
    el.innerHTML = `
      <header class="vd-head">
        <span class="vd-live"></span>
        <div class="vd-title"><strong>Voice connected</strong><small>${esc(call.roomName)}</small></div>
        <button class="vbtn vbtn--danger" data-act="leave" title="Disconnect">${I.leave}</button>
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
