import { Controller } from "@hotwired/stimulus"

// Side panel for a message's replies. Lives in the "thread" turbo-frame of the room.
export default class extends Controller {
  static targets = [ "list", "form", "text" ]

  connect() {
    this.#scrollToEnd()
    this.observer = new MutationObserver(() => this.#scrollToEnd())
    this.observer.observe(this.listTarget, { childList: true, subtree: true })
  }

  disconnect() {
    this.observer?.disconnect()
  }

  close() {
    this.element.closest("turbo-frame").replaceChildren()
  }

  sent(event) {
    if (!event.detail.success) return
    this.formTarget.reset()
    this.textTarget.focus()
  }

  submitOnEnter(event) {
    if (event.key === "Enter" && !event.shiftKey && !event.isComposing) {
      event.preventDefault()
      if (this.textTarget.value.trim()) this.formTarget.requestSubmit()
    }
  }

  #scrollToEnd() {
    this.listTarget.scrollTop = this.listTarget.scrollHeight
  }
}
