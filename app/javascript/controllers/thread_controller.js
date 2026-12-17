import { Controller } from "@hotwired/stimulus"
import { get } from "@rails/request.js"

const WIDTH_KEY = "thread-width"
const MIN_WIDTH = 320
const KEYBOARD_STEP = 32

// Side panel for a message's thread. It lives in the "thread" turbo-frame of the room; the list and the composer
// inside are the room's own (messages and composer controllers), scoped to the thread.
export default class extends Controller {
  static targets = [ "area" ]
  static values = { id: Number, refreshUrl: String, loadedAt: Number }

  #lastLoadedAt
  #connected = false

  connect() {
    this.#restoreWidth()
    requestAnimationFrame(() => this.#describeSeparator())
    this.#listenToBackButton()
    this.#putThreadInUrl()
    if (this.idValue) window.dispatchEvent(new CustomEvent("thread:opened", { detail: { id: this.idValue } }))
    if (!this.hasAreaTarget) return // the notice for a deleted message has no list

    this.#lastLoadedAt = this.loadedAtValue
    this.#wireReplies()
    this.observer = new MutationObserver((records) => { this.#wireReplies(); this.#returnFocusAfterEdit(); this.#trackLoaded(records) })
    this.observer.observe(this.areaTarget, { childList: true, subtree: true })
    this.#publishComposerSize()
    this.#watchConnection()
  }

  disconnect() {
    window.removeEventListener("popstate", this.#onPopState)
    this.#takeThreadOutOfUrl()
    this.observer?.disconnect()
    this.sizeObserver?.disconnect()
    this.connectionObserver?.disconnect()
  }

  // The panel is in the address (?thread=ID), so reloading, going back and sharing the link keep it. Opening one pushes
  // an entry, so Back closes it; closing it, or opening another in its place, only rewrites the current one.

  #onPopState = () => {
    if (!new URL(location.href).searchParams.has("thread")) this.element.closest("turbo-frame")?.replaceChildren()
  }

  #listenToBackButton() {
    window.addEventListener("popstate", this.#onPopState)
  }

  #putThreadInUrl() {
    if (!this.hasIdValue || !this.idValue) return

    const url = new URL(location.href)
    const current = url.searchParams.get("thread")
    if (current == this.idValue) return

    url.searchParams.set("thread", this.idValue)
    current ? history.replaceState(history.state, "", url) : history.pushState(history.state, "", url)
  }

  // Deferred: when a thread opens in place of another, the new panel has connected by the time this runs.
  #takeThreadOutOfUrl() {
    const id = this.idValue
    setTimeout(() => {
      const url = new URL(location.href)
      if (id && url.searchParams.get("thread") == id && !document.querySelector("[data-controller~=thread][data-thread-id-value]")) {
        url.searchParams.delete("thread")
        history.replaceState(history.state, "", url)
      }
    })
  }

  // Esc closes an open edit box first, and only then the panel. The keyboard goes back to the room's composer.
  close(event) {
    if (event?.type === "keydown" && event.target.closest(".message__body-content--editing")) return
    this.element.closest("turbo-frame").replaceChildren()
    if (!this.#usingTouchDevice) document.querySelector("#composer lexxy-editor")?.focus()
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
    requestAnimationFrame(() => this.#describeSeparator())
  }

  #setWidth(width) {
    const clamped = Math.round(Math.min(Math.max(width, MIN_WIDTH), window.innerWidth * 0.8))
    document.documentElement.style.setProperty("--thread-width", `${clamped}px`)
    localStorage.setItem(WIDTH_KEY, clamped)
    this.#describeSeparator(clamped)
  }

  // The resize handle is a separator you can move: tell assistive technology where it is and how far it goes.
  #describeSeparator(width = this.element.getBoundingClientRect().width) {
    const handle = this.element.querySelector(".thread__resize")
    if (!handle) return

    handle.setAttribute("aria-valuemin", MIN_WIDTH)
    handle.setAttribute("aria-valuemax", Math.round(window.innerWidth * 0.8))
    handle.setAttribute("aria-valuenow", Math.round(width))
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

  // The room's refresh after a dropped connection brings root messages only. The panel catches up on its own replies
  // each time its stream (re)connects, like refresh-room does for the room, including the first time, for whatever
  // arrived between rendering the panel and subscribing.
  #watchConnection() {
    const source = this.element.querySelector("turbo-cable-stream-source")
    if (!source) return

    const check = () => {
      const connected = source.hasAttribute("connected")
      if (connected && !this.#connected) this.#catchUp()
      this.#connected = connected
    }
    this.connectionObserver = new MutationObserver(check)
    this.connectionObserver.observe(source, { attributes: true, attributeFilter: [ "connected" ] })
    check()
  }

  #catchUp() {
    get(this.refreshUrlValue, { query: { since: this.#lastLoadedAt, shown: this.#shownReplyIds }, responseKind: "turbo-stream" })
  }

  // Only a reply that arrives while connected moves where the next catch-up starts (see refresh_room_controller.js):
  // one posted while disconnected can be newer than others missed meanwhile.
  #trackLoaded(records) {
    if (!this.#connected) return

    for (const record of records) {
      for (const node of record.addedNodes) {
        if (node.nodeType === Node.ELEMENT_NODE && node.matches(".thread__messages > .message[data-message-updated-at]")) {
          this.#lastLoadedAt = Math.max(this.#lastLoadedAt, Number(node.dataset.messageUpdatedAt))
        }
      }
    }
  }

  get #shownReplyIds() {
    return [ ...this.areaTarget.querySelectorAll(".thread__messages > .message[data-message-id]:not([data-pending-message])") ].map(message => message.dataset.messageId).join(",")
  }

  get #usingTouchDevice() {
    return "ontouchstart" in window || navigator.maxTouchPoints > 0
  }

  // Saving or cancelling an edit removes the focused editor: hand the focus back to the thread composer.
  #returnFocusAfterEdit() {
    const editing = !!this.areaTarget.querySelector(".message__body-content--editing")
    if (this.wasEditing && !editing) this.areaTarget.querySelector(".thread__composer lexxy-editor")?.focus()
    this.wasEditing = editing
  }
}
