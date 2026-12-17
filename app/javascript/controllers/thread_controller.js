import { Controller } from "@hotwired/stimulus"

const WIDTH_KEY = "thread-width"
const MIN_WIDTH = 320
const KEYBOARD_STEP = 32

// Side panel for a message's thread. It lives in the "thread" turbo-frame of the room; the list and the composer
// inside are the room's own (messages and composer controllers), scoped to the thread.
export default class extends Controller {
  static targets = [ "area" ]

  connect() {
    this.#restoreWidth()
    this.#wireReplies()
    this.observer = new MutationObserver(() => { this.#wireReplies(); this.#returnFocusAfterEdit() })
    this.observer.observe(this.areaTarget, { childList: true, subtree: true })
    this.#publishComposerSize()
  }

  disconnect() {
    this.observer?.disconnect()
    this.sizeObserver?.disconnect()
  }

  // Esc closes an open edit box first, and only then the panel.
  close(event) {
    if (event?.type === "keydown" && event.target.closest(".message__body-content--editing")) return
    this.element.closest("turbo-frame").replaceChildren()
  }

  // The room has a global "Up edits my last message" shortcut: inside the panel Up belongs to the thread.
  isolateArrowUp(event) {
    event.stopPropagation()
  }

  // Resizing: drag the left edge (or use the arrow keys on it); the width is remembered.

  startResize(event) {
    event.preventDefault()
    const handle = event.currentTarget
    handle.setPointerCapture(event.pointerId)

    const move = ({ clientX }) => this.#setWidth(window.innerWidth - clientX)
    const stop = () => {
      handle.removeEventListener("pointermove", move)
      handle.removeEventListener("pointerup", stop)
      handle.removeEventListener("pointercancel", stop)
    }
    handle.addEventListener("pointermove", move)
    handle.addEventListener("pointerup", stop)
    handle.addEventListener("pointercancel", stop)
  }

  resizeByKeyboard(event) {
    const direction = { ArrowLeft: 1, ArrowRight: -1 }[event.key]
    if (direction) {
      event.preventDefault()
      this.#setWidth(this.element.getBoundingClientRect().width + direction * KEYBOARD_STEP)
    }
  }

  resetWidth() {
    localStorage.removeItem(WIDTH_KEY)
    document.documentElement.style.removeProperty("--thread-width")
  }

  #setWidth(width) {
    const clamped = Math.round(Math.min(Math.max(width, MIN_WIDTH), window.innerWidth * 0.8))
    document.documentElement.style.setProperty("--thread-width", `${clamped}px`)
    localStorage.setItem(WIDTH_KEY, clamped)
  }

  #restoreWidth() {
    const width = parseInt(localStorage.getItem(WIDTH_KEY))
    if (width) this.#setWidth(width)
  }

  // The composer floats over the end of the list; the blur behind it (threads.css) is as tall as the composer.
  // Published on the panel itself, not on <body>, so switching threads can't wipe it.
  #publishComposerSize() {
    const composer = this.areaTarget.querySelector(".thread__composer")
    if (!composer) return

    const publish = () => this.element.style.setProperty("--thread-composer-size", `${composer.offsetHeight}px`)
    this.sizeObserver = new ResizeObserver(publish)
    this.sizeObserver.observe(composer)
    publish()
  }

  // "Reply" on a message quotes it into the composer: inside the panel that is the thread's composer.
  #wireReplies() {
    const composer = this.areaTarget.querySelector("[data-controller~=composer]")
    if (!composer) return

    // Messages come with the room's composer as their reply outlet (messages_helper.rb): point them at the thread's.
    this.areaTarget.querySelectorAll(".message").forEach(message => {
      message.dataset.replyComposerOutlet = `#${composer.id}`
    })
  }

  // Saving or cancelling an edit removes the focused editor: hand the focus back to the thread composer.
  #returnFocusAfterEdit() {
    const editing = !!this.areaTarget.querySelector(".message__body-content--editing")
    if (this.wasEditing && !editing) this.areaTarget.querySelector(".thread__composer lexxy-editor")?.focus()
    this.wasEditing = editing
  }
}
