import { Controller } from "@hotwired/stimulus"
import call from "models/voice_call"
import dock from "lib/voice/dock"

// Renders the call dock. Lives in a data-turbo-permanent element,
// so it (and the call) survives navigation between rooms.
export default class extends Controller {
  static targets = [ "root" ]

  connect() {
    this.onChange = () => this.render()
    this.onSpeaking = () => this.#syncSpeaking()
    call.addEventListener("change", this.onChange)
    call.addEventListener("speaking", this.onSpeaking)
    this.render()
  }

  disconnect() {
    call.removeEventListener("change", this.onChange)
    call.removeEventListener("speaking", this.onSpeaking)
  }

  act(event) {
    const btn = event.target.closest("[data-act]")
    if (!btn) return
    const [ name, id ] = btn.dataset.act.split(":")
    if (name === "leave") call.leave()
    else if (name === "dismiss") call.dismissNotice()
    else if (name === "mute") call.toggleMute()
    else if (name === "share") call.toggleShare()
    else if (name === "watch") call.watch(id)
    else if (name === "unwatch") call.watch(id, false)
    else if (name === "fs") call.fullscreen(this.rootTarget.querySelector(`[data-fs="${CSS.escape(id)}"]`))
  }

  render() {
    this.rootTarget.hidden = !call.joined && !call.notice
    if (this.rootTarget.hidden) { this.view = null; return this.rootTarget.replaceChildren() }
    if (!this.view) {
      this.view = Object.assign(document.createElement("div"), { className: "voice-view " + dock.cls })
      this.rootTarget.replaceChildren(this.view)
    }
    dock.render(call, this.view)
    this.#syncSpeaking()
  }

  #syncSpeaking() {
    this.rootTarget.querySelectorAll("[data-pid]").forEach(el => {
      const p = call.participants.find(x => String(x.id) === el.dataset.pid)
      el.toggleAttribute("data-speaking", !!p?.speaking)
    })
  }
}
