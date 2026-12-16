import { Controller } from "@hotwired/stimulus"
import call from "models/voice_call"

export default class extends Controller {
  static values = { name: String }

  join() { call.join(Current.room.id, this.nameValue) }
}
