import { Controller } from "@hotwired/stimulus"
import call from "models/voice_call"
import dock from "prototypes/voice/dock"
import stage from "prototypes/voice/stage"
import float from "prototypes/voice/float"

const VARIANTS = [ dock, stage, float ]
const KEY = "voice-ui"

// Hosts whichever call UI variant is selected. Lives in a data-turbo-permanent element,
// so it (and the call) survives navigation between rooms.
export default class extends Controller {
  static targets = [ "root", "picker", "highlight" ]

  connect() {
    this.ui = JSON.parse(localStorage.getItem(KEY) || "{}")
    this.items = [ ...this.pickerTarget.querySelectorAll(".proto-picker-item") ]
    this.onChange = () => this.render()
    this.onSpeaking = () => this.#syncSpeaking()
    call.addEventListener("change", this.onChange)
    call.addEventListener("speaking", this.onSpeaking)
    this.onKey = this.#key.bind(this)
    document.addEventListener("keydown", this.onKey)
    this.onResize = () => { this.#moveHighlight(); this.#clamp() }
    window.addEventListener("resize", this.onResize)
    document.addEventListener("turbo:load", this.#keepParam)
    this.#setActive(this.#initial())
    requestAnimationFrame(() => requestAnimationFrame(() => this.pickerTarget.setAttribute("data-ready", "")))
  }

  disconnect() {
    call.removeEventListener("change", this.onChange)
    call.removeEventListener("speaking", this.onSpeaking)
    document.removeEventListener("keydown", this.onKey)
    window.removeEventListener("resize", this.onResize)
    document.removeEventListener("turbo:load", this.#keepParam)
  }

  pick({ currentTarget }) { this.#setActive(this.items.indexOf(currentTarget)) }

  act(event) {
    const btn = event.target.closest("[data-act]")
    if (!btn) return
    const [ name, id ] = btn.dataset.act.split(":")
    if (name === "leave") call.leave()
    else if (name === "mute") call.toggleMute()
    else if (name === "share") call.toggleShare()
    else if (name === "watch") call.watch(id)
    else if (name === "unwatch") call.watch(id, false)
    else if (name === "fs") call.fullscreen(this.rootTarget.querySelector(`[data-fs="${CSS.escape(id)}"]`))
    else if (name === "size") { this.#save({ big: !this.ui.big }); this.render() }
  }

  // --- floating window drag ---
  dragStart(event) {
    const head = event.target.closest("[data-drag]")
    if (!head || event.target.closest("button")) return
    const win = this.view
    const r = win.getBoundingClientRect()
    const dx = event.clientX - r.left, dy = event.clientY - r.top
    const move = e => {
      win.style.left = Math.min(Math.max(0, e.clientX - dx), innerWidth - win.offsetWidth) + "px"
      win.style.top = Math.min(Math.max(0, e.clientY - dy), innerHeight - 60) + "px"
      win.style.right = win.style.bottom = "auto"
    }
    const up = () => {
      removeEventListener("pointermove", move)
      removeEventListener("pointerup", up)
      this.#save({ pos: { left: win.style.left, top: win.style.top } })
    }
    addEventListener("pointermove", move)
    addEventListener("pointerup", up)
    event.preventDefault()
  }

  render() {
    const def = VARIANTS[this.current]
    this.rootTarget.hidden = !call.joined
    document.body.dataset.voice = call.joined ? def.cls : ""
    if (!call.joined) { this.#pad(0); return }
    if (this.view?.dataset.variant !== String(this.current)) this.#mountView(def)
    def.render(call, this.view, this.ui)
    this.#syncSpeaking()
    if (def.pushesContent) this.#observePad(); else this.#pad(0)
    if (def.draggable) this.#restorePos()
  }

  // --- internals ---

  #mountView(def) {
    this.rootTarget.replaceChildren()
    this.view = Object.assign(document.createElement("div"), { className: "voice-view " + def.cls })
    this.view.dataset.variant = this.current
    this.rootTarget.append(this.view)
    this.padObserver?.disconnect()
    this.padObserver = null
  }

  #observePad() {
    if (this.padObserver) return
    this.padObserver = new ResizeObserver(() => this.#pad(this.view.offsetHeight))
    this.padObserver.observe(this.view)
  }

  #pad(px) { document.body.style.setProperty("--voice-pad", px + "px") }

  #syncSpeaking() {
    this.rootTarget.querySelectorAll("[data-pid]").forEach(el => {
      const p = call.participants.find(x => String(x.id) === el.dataset.pid)
      el.toggleAttribute("data-speaking", !!p?.speaking)
    })
  }

  #restorePos() {
    const pos = this.ui.pos
    if (pos) { Object.assign(this.view.style, pos, { right: "auto", bottom: "auto" }); this.#clamp() }
  }

  #clamp() {
    const v = this.view
    if (!v || !this.ui.pos) return
    v.style.left = Math.min(parseFloat(v.style.left) || 0, Math.max(0, innerWidth - v.offsetWidth)) + "px"
    v.style.top = Math.min(parseFloat(v.style.top) || 0, Math.max(0, innerHeight - 60)) + "px"
  }

  #save(patch) {
    this.ui = { ...this.ui, ...patch }
    localStorage.setItem(KEY, JSON.stringify(this.ui))
  }

  // --- picker (spec: PICKER.md) ---
  #initial() {
    const v = parseInt(new URLSearchParams(location.search).get("v"), 10) || parseInt(localStorage.getItem(KEY + "-v"), 10) || 1
    return Math.min(Math.max(v, 1), VARIANTS.length) - 1
  }

  #setActive(i) {
    if (i < 0 || i >= VARIANTS.length) return
    this.current = i
    this.items.forEach((el, j) => {
      el.toggleAttribute("data-active", j === i)
      j === i ? el.setAttribute("aria-current", "true") : el.removeAttribute("aria-current")
    })
    this.#moveHighlight()
    localStorage.setItem(KEY + "-v", i + 1)
    this.#keepParam()
    this.rootTarget.replaceChildren()
    this.view = null
    this.render()
  }

  #keepParam = () => {
    const url = new URL(location)
    url.searchParams.set("v", this.current + 1)
    history.replaceState(history.state, "", url)
  }

  #moveHighlight() {
    const el = this.items[this.current]
    this.highlightTarget.style.width = el.offsetWidth + "px"
    this.highlightTarget.style.transform = `translateX(${el.offsetLeft}px)`
  }

  #key(e) {
    if (/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName) || e.target.isContentEditable) return
    if (e.metaKey || e.ctrlKey || e.altKey) return
    const n = parseInt(e.key, 10)
    if (n >= 1 && n <= VARIANTS.length) this.#setActive(n - 1)
    else if (e.key === "ArrowRight") this.#setActive((this.current + 1) % VARIANTS.length)
    else if (e.key === "ArrowLeft") this.#setActive((this.current - 1 + VARIANTS.length) % VARIANTS.length)
  }
}
