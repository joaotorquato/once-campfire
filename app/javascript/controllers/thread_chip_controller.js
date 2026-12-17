import { Controller } from "@hotwired/stimulus"

const SEEN_PREFIX = "thread-seen-"
const BASELINE_KEY = "thread-seen-baseline"

// The chip under a message with a thread. Participants (the author and everyone who replied) see "New" while it holds
// replies from others they haven't opened yet. What was seen is kept in this browser, so it isn't shared across devices.
// Replies from before this browser first showed a chip count as seen, so a thread doesn't light up for old replies.
// From a page without the panel (search results), the link opens the room with the thread open.
export default class extends Controller {
  static values = { id: Number, roomUrl: String, participants: Array, lastReplyAt: Number, lastReplier: Number }

  connect() {
    if (this.#panelOpen) this.#markSeen()
    this.#render()
  }

  // The panel of this thread opened, whichever way (this chip, the message's thread button, a link).
  opened({ detail }) {
    if (detail.id === this.idValue) this.#markSeen()
  }

  open(event) {
    this.#markSeen()
    if (!document.querySelector("turbo-frame#thread")) {
      event.preventDefault()
      Turbo.visit(this.roomUrlValue)
    }
  }

  #render() {
    const badge = this.element.querySelector(".thread-chip__new")
    const fresh = this.#fresh
    this.element.classList.toggle("thread-chip--new", fresh)
    if (badge) badge.hidden = !fresh
  }

  get #fresh() {
    const me = window.Current?.user?.id
    if (!me || !this.participantsValue.includes(me) || this.lastReplierValue === me) return false

    return this.lastReplyAtValue > Math.max(this.#seenAt, this.#baseline)
  }

  get #seenAt() {
    return parseInt(localStorage.getItem(SEEN_PREFIX + this.idValue)) || 0
  }

  get #baseline() {
    let baseline = parseInt(localStorage.getItem(BASELINE_KEY))
    if (!baseline) {
      baseline = Date.now()
      localStorage.setItem(BASELINE_KEY, baseline)
    }
    return baseline
  }

  get #panelOpen() {
    return !!document.querySelector(`aside.thread[data-thread-id-value="${this.idValue}"]`)
  }

  #markSeen() {
    localStorage.setItem(SEEN_PREFIX + this.idValue, Math.max(this.lastReplyAtValue, Date.now()))
    this.#render()
  }
}
