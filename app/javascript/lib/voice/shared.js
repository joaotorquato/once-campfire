export const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]))

const svg = d => `<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`

export const I = {
  mic: svg('<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>'),
  micOff: svg('<path d="M3 3l18 18M9 9v2a3 3 0 0 0 5 2M15 10V6a3 3 0 0 0-5.6-1.5M5 11a7 7 0 0 0 11 5.7M19 11a7 7 0 0 1-.6 2.8M12 18v3"/>'),
  screen: svg('<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/>'),
  leave: svg('<path d="M3 15c5-5 13-5 18 0l-2.5 2.5-3-1.5v-2.5c-2-.7-4-.7-6 0V16l-3 1.5z"/>'),
  expand: svg('<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>'),
  close: svg('<path d="M6 6l12 12M18 6L6 18"/>'),
  size: svg('<path d="M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7"/>'),
  speaker: svg('<path d="M4 9v6h4l5 4V5L8 9zM17 8a5 5 0 0 1 0 8"/>'),
  play: svg('<path d="M7 5l12 7-12 7z"/>')
}

const fallback = id => `hsl(${(Number(id) * 137) % 360} 45% 38%)`

export function avatar(p) {
  const initials = esc(p.user.name.split(/\s+/).map(w => w[0]).slice(0, 2).join("").toUpperCase())
  const img = p.user.avatar ? `<img src="${esc(p.user.avatar)}" alt="">` : ""
  return `<span class="vav" data-pid="${esc(p.id)}" style="background:${esc(p.user.color || fallback(p.user.id))}">${initials}${img}</span>`
}

export const label = p => p.self ? "You" : p.user.name
export const mutedBadge = p => p.muted ? `<span class="vmuted" title="Muted">${I.micOff}</span>` : ""

// Mic / share / leave buttons, same behaviour in every variant.
export function controls(call, { leave = true } = {}) {
  return `
    <button class="vbtn ${call.muted ? "is-off" : ""}" data-act="mute" aria-pressed="${call.muted}" aria-label="${call.muted ? "Unmute" : "Mute"}" title="${call.muted ? "Unmute" : "Mute"}">${call.muted ? I.micOff : I.mic}</button>
    ${call.canShare ? `<button class="vbtn ${call.sharing ? "is-on" : ""}" data-act="share" aria-pressed="${call.sharing}" title="${call.sharing ? "Stop sharing" : "Share your screen"}">${I.screen}</button>` : ""}
    ${leave ? `<button class="vbtn vbtn--danger" data-act="leave" aria-label="Disconnect" title="Disconnect">${I.leave}</button>` : ""}`
}

export const watchingList = call => call.participants.filter(p => p.screen && call.watching.has(p.id))

// Put each stream's <video> into its [data-slot] placeholder (video elements outlive re-renders).
export function attachVideos(call, el) {
  el.querySelectorAll("[data-slot]").forEach(slot => {
    const p = call.participants.find(x => String(x.id) === slot.dataset.slot)
    const v = p && call.video(p)
    if (v) { slot.append(v); v.play().catch(() => {}) }
  })
}
