import { Controller } from "@hotwired/stimulus"
import call from "models/voice_call"

// Sidebar voice button for one room: join its call, or leave it if you're already in it.
export default class extends Controller {
  static values = { roomId: Number, name: String }
  static targets = [ "button", "label" ]

  connect() {
    this.onChange = () => this.#render()
    call.addEventListener("change", this.onChange)
    this.#render()
  }

  disconnect() { call.removeEventListener("change", this.onChange) }

  toggle() { call.roomId === this.roomIdValue ? call.leave() : call.join(this.roomIdValue, this.nameValue) }

  // The button is a toggle: say which way it's pressed, and what pressing it does.
  #render() {
    const connected = call.roomId === this.roomIdValue
    this.element.toggleAttribute("data-voice-connected", connected)
    if (!this.hasButtonTarget) return

    const text = `${connected ? "Leave" : "Join"} voice in ${this.nameValue}`
    this.buttonTarget.setAttribute("aria-pressed", connected)
    this.buttonTarget.title = text
    if (this.hasLabelTarget) this.labelTarget.textContent = text
  }
}
