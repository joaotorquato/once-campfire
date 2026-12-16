import { Controller } from "@hotwired/stimulus"

// Prototype picker for the voice button placement: switches html[data-voice-btn] (1..N). Markup/behaviour per the picker spec.
export default class extends Controller {
  static targets = [ "item", "highlight" ]

  connect() {
    const v = parseInt(new URLSearchParams(location.search).get("v"), 10) || parseInt(localStorage.getItem("voice-btn-v"), 10) || 1
    this.set(Math.min(Math.max(v, 1), this.itemTargets.length) - 1)
    this.onKey = this.#key.bind(this)
    this.onResize = () => this.#move()
    this.keepParam = () => this.#param()
    document.addEventListener("keydown", this.onKey)
    window.addEventListener("resize", this.onResize)
    document.addEventListener("turbo:load", this.keepParam)
    requestAnimationFrame(() => requestAnimationFrame(() => this.element.setAttribute("data-ready", "")))
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKey)
    window.removeEventListener("resize", this.onResize)
    document.removeEventListener("turbo:load", this.keepParam)
  }

  pick({ currentTarget }) { this.set(this.itemTargets.indexOf(currentTarget)) }

  set(i) {
    this.current = i
    this.itemTargets.forEach((el, j) => {
      el.toggleAttribute("data-active", j === i)
      j === i ? el.setAttribute("aria-current", "true") : el.removeAttribute("aria-current")
    })
    document.documentElement.dataset.voiceBtn = i + 1
    localStorage.setItem("voice-btn-v", i + 1)
    this.#move()
    this.#param()
  }

  #param() {
    const url = new URL(location)
    url.searchParams.set("v", this.current + 1)
    history.replaceState(history.state, "", url)
  }

  #move() {
    const el = this.itemTargets[this.current]
    this.highlightTarget.style.width = el.offsetWidth + "px"
    this.highlightTarget.style.transform = `translateX(${el.offsetLeft}px)`
  }

  #key(e) {
    if (/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName) || e.target.isContentEditable) return
    if (e.metaKey || e.ctrlKey || e.altKey) return
    const n = parseInt(e.key, 10), count = this.itemTargets.length
    if (n >= 1 && n <= count) this.set(n - 1)
    else if (e.key === "ArrowRight") this.set((this.current + 1) % count)
    else if (e.key === "ArrowLeft") this.set((this.current - 1 + count) % count)
  }
}
