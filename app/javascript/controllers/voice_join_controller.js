import { Controller } from "@hotwired/stimulus"
import call from "models/voice_call"

// Sidebar voice button for one room: join its call, or leave it if you're already in it.
export default class extends Controller {
  static values = { roomId: Number, name: String }

  connect() {
    this.onChange = () => this.element.toggleAttribute("data-voice-connected", call.roomId === this.roomIdValue)
    call.addEventListener("change", this.onChange)
    this.onChange()
  }

  disconnect() { call.removeEventListener("change", this.onChange) }

  toggle() { call.roomId === this.roomIdValue ? call.leave() : call.join(this.roomIdValue, this.nameValue) }
}
