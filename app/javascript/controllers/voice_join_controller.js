import { Controller } from "@hotwired/stimulus"
import call from "models/voice_call"

// Room-nav buttons: join this room's voice, or (prototype only) a fake roster.
export default class extends Controller {
  static values = { name: String }

  join() { call.join(Current.room.id, this.nameValue) }
  demo() { call.join(Current.room.id, this.nameValue, { demo: true }) }
}
