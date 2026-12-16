import { esc, I, avatar, label, mutedBadge, controls, watchingList, attachVideos } from "prototypes/voice/shared"

// Variant 3 — "Float": a draggable mini window that grows into a video window when you watch a stream.
export default {
  cls: "vfloat",
  draggable: true,
  render(call, el, ui) {
    const watching = watchingList(call)
    el.dataset.size = watching.length ? (ui.big ? "big" : "video") : "audio"
    el.innerHTML = `
      <header class="vf-head" data-drag>
        <span class="vd-live"></span>
        <strong class="vf-room">${esc(call.roomName)}</strong>
        ${watching.length ? `<button class="vbtn vbtn--ghost" data-act="size" title="Resize">${I.size}</button>` : ""}
        <button class="vbtn vbtn--ghost" data-act="leave" title="Disconnect">${I.leave}</button>
      </header>
      ${watching.map(p => `
        <div class="vf-stream" data-fs="${esc(p.id)}">
          <div data-slot="${esc(p.id)}"></div>
          <span class="vd-tag">${esc(label(p))}'s screen</span>
          <div class="vd-tools">
            <button class="vbtn vbtn--glass" data-act="fs:${esc(p.id)}" title="Full screen">${I.expand}</button>
            <button class="vbtn vbtn--glass" data-act="unwatch:${esc(p.id)}" title="Stop watching">${I.close}</button>
          </div>
        </div>`).join("")}
      <ul class="vf-people">
        ${call.participants.map(p => `
          <li title="${esc(label(p))}">
            <span class="vf-av">${avatar(p)}${mutedBadge(p)}</span>
            ${p.screen && !p.self && !call.watching.has(p.id) ? `<button class="vpill" data-act="watch:${esc(p.id)}">${I.play}Live</button>` : ""}
            ${p.screen && p.self ? `<span class="vpill vpill--live">Live</span>` : ""}
          </li>`).join("")}
      </ul>
      <footer class="vf-ctl">${controls(call, { leave: false })}</footer>`
    attachVideos(call, el)
  }
}
