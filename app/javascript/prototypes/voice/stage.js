import { esc, I, avatar, label, mutedBadge, controls, watchingList, attachVideos } from "prototypes/voice/shared"

// Variant 2 — "Stage": a call bar under the nav; watching a stream opens a stage above the chat.
export default {
  cls: "vstage",
  pushesContent: true,
  render(call, el) {
    const watching = watchingList(call)
    el.innerHTML = `
      <div class="vs-bar">
        <span class="vs-room">${I.speaker}<span>${esc(call.roomName)}</span></span>
        <ul class="vs-people">
          ${call.participants.map(p => `
            <li>
              ${avatar(p)}<span class="vs-name">${esc(label(p))}</span>${mutedBadge(p)}
              ${p.screen && !p.self && !call.watching.has(p.id) ? `<button class="vpill" data-act="watch:${esc(p.id)}">${I.play}Watch</button>` : ""}
              ${p.screen && p.self ? `<span class="vpill vpill--live">Sharing</span>` : ""}
            </li>`).join("")}
        </ul>
        <div class="vs-ctl">${controls(call)}</div>
      </div>
      ${watching.length ? `
        <div class="vs-stage" data-n="${watching.length}">
          ${watching.map(p => `
            <div class="vs-tile" data-fs="${esc(p.id)}">
              <div data-slot="${esc(p.id)}"></div>
              <span class="vd-tag">${esc(label(p))}'s screen</span>
              <div class="vd-tools">
                <button class="vbtn vbtn--glass" data-act="fs:${esc(p.id)}" title="Full screen">${I.expand}</button>
                <button class="vbtn vbtn--glass" data-act="unwatch:${esc(p.id)}" title="Stop watching">${I.close}</button>
              </div>
            </div>`).join("")}
        </div>` : ""}`
    attachVideos(call, el)
  }
}
