import { Controller } from "@hotwired/stimulus"

// Hover title of the "(edited)" tag: when, in the viewer's time zone and format.
export default class extends Controller {
  static values = { at: String }

  connect() {
    const when = new Intl.DateTimeFormat(undefined, { timeStyle: "short", dateStyle: "short" }).format(new Date(this.atValue))
    this.element.title = `Edited ${when}`
  }
}
