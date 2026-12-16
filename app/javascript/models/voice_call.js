import { cable } from "@hotwired/turbo-rails"

const ICE = { iceServers: [ { urls: "stun:stun.l.google.com:19302" } ] }

// One call at a time, shared by every page (Turbo navigation never reloads this module),
// so the call survives moving between rooms. Views subscribe to "change" / "speaking".
class VoiceCall extends EventTarget {
  roomId = null
  roomName = ""
  muted = false
  me = null
  peers = new Map()   // id -> participant
  watching = new Set()

  get joined() { return this.roomId !== null }
  get participants() { return this.me ? [ this.me, ...this.peers.values() ] : [] }
  get sharing() { return !!this.me?.screen }

  async join(roomId, roomName, { demo = false } = {}) {
    if (this.joined) this.leave()
    this.roomId = roomId
    this.roomName = roomName
    this.demo = demo
    this.muted = false
    this.id = crypto.randomUUID()
    this.ctx ||= new AudioContext()
    this.ctx.resume()
    this.audioHost ||= Object.assign(document.createElement("div"), { hidden: true })
    document.body.append(this.audioHost)

    if (demo) {
      this.me = this.#participant(this.id, { id: Current.user.id, name: "You", avatar: null }, true)
      this.#startDemo()
    } else {
      try {
        this.mic = await navigator.mediaDevices.getUserMedia({ audio: true })
      } catch (e) {
        this.roomId = null
        alert("Microphone unavailable: " + e.message)
        return this.#changed()
      }
      this.me = this.#participant(this.id, { id: Current.user.id, name: "You", avatar: null }, true)
      this.#listen(this.me, this.mic)
      this.channel = await cable.subscribeTo(
        { channel: "VoiceChannel", room_id: roomId, peer_id: this.id },
        { received: this.#received.bind(this) }
      )
      this.#send("*", { hello: true })
    }
    this.#changed()
  }

  leave() {
    clearInterval(this.demoTimer)
    clearInterval(this.meter)
    this.meter = null
    this.channel?.unsubscribe()
    this.channel = null
    this.peers.forEach(p => { p.pc?.close(); p.audioEl?.remove() })
    this.peers.clear()
    this.watching.clear()
    this.mic?.getTracks().forEach(t => t.stop())
    this.me?.screen?.getTracks().forEach(t => t.stop())
    this.mic = this.me = null
    this.roomId = null
    if (document.fullscreenElement) document.exitFullscreen()
    this.#changed()
  }

  toggleMute() {
    this.muted = !this.muted
    this.mic?.getAudioTracks().forEach(t => t.enabled = !this.muted)
    this.me.muted = this.muted
    this.#send("*", { muted: this.muted })
    this.#changed()
  }

  async toggleShare() {
    if (this.sharing) return this.#stopShare()
    let stream
    try {
      stream = await navigator.mediaDevices.getDisplayMedia({ video: true, audio: true })
    } catch { return }
    stream.getVideoTracks()[0].onended = () => this.#stopShare()
    this.me.screen = stream
    this.#send("*", { screen: stream.id })
    this.peers.forEach(p => this.#addScreen(p))
    this.#changed()
  }

  watch(id, on = true) {
    on ? this.watching.add(id) : this.watching.delete(id)
    this.#changed()
  }

  video(p) {
    if (!p.screen) return null
    if (!p.videoEl) {
      p.videoEl = Object.assign(document.createElement("video"), { autoplay: true, playsInline: true, muted: !!p.self || !p.screen.getAudioTracks().length })
    }
    if (p.videoEl.srcObject !== p.screen) p.videoEl.srcObject = p.screen
    return p.videoEl
  }

  fullscreen(el) {
    document.fullscreenElement ? document.exitFullscreen() : el.requestFullscreen?.()
  }

  // --- internals ---

  #stopShare() {
    const s = this.me.screen
    if (!s) return
    s.getTracks().forEach(t => t.stop())
    this.me.screen = null
    this.watching.delete(this.me.id)
    this.peers.forEach(p => { p.senders.forEach(x => p.pc.removeTrack(x)); p.senders = [] })
    this.#send("*", { screen: null })
    this.#changed()
  }

  #addScreen(p) {
    this.me.screen.getTracks().forEach(t => p.senders.push(p.pc.addTrack(t, this.me.screen)))
  }

  #participant(id, user, self = false) {
    return { id, user, self, muted: false, speaking: false, screen: null, screenId: null, senders: [] }
  }

  #received({ event, from, to, user, payload }) {
    if (event === "self") { Object.assign(this.me.user, user); return this.#changed() }
    if (!this.channel || from === this.id) return
    if (event === "leave") return this.#drop(from)
    if (to !== "*" && to !== this.id) return
    if (payload.hello) return this.#peer(from, user)           // we are the existing peer: we initiate
    const p = this.#peer(from, user, false)
    if (payload.muted !== undefined) { p.muted = payload.muted; this.#changed() }
    if (payload.screen !== undefined) {
      p.screenId = payload.screen
      if (!payload.screen) { p.screen = null; this.watching.delete(p.id) }
      this.#changed()
    }
    // serialize: a candidate must not overtake the offer/answer still being applied
    if (payload.description || payload.candidate) p.chain = (p.chain || Promise.resolve()).then(() => this.#negotiate(p, payload))
  }

  #peer(id, user, initiator = true) {
    if (this.peers.has(id)) return this.peers.get(id)
    const p = Object.assign(this.#participant(id, user), { pc: new RTCPeerConnection(ICE), polite: !initiator, making: false })
    const { pc } = p
    this.peers.set(id, p)
    this.mic.getTracks().forEach(t => pc.addTrack(t, this.mic))
    if (this.muted) this.#send(id, { muted: true })
    if (this.sharing) { this.#send(id, { screen: this.me.screen.id }); this.#addScreen(p) }
    pc.onicecandidate = e => e.candidate && this.#send(id, { candidate: e.candidate })
    pc.onnegotiationneeded = async () => {
      try {
        p.making = true
        await pc.setLocalDescription()
        this.#send(id, { description: pc.localDescription })
      } finally { p.making = false }
    }
    pc.ontrack = ({ streams: [ stream ] }) => {
      if (stream.id === p.screenId || stream.getVideoTracks().length) {
        p.screen = stream
        stream.onremovetrack = () => { if (!stream.getTracks().length) { p.screen = null; this.#changed() } }
      } else if (!p.audioEl) {
        p.audioEl = Object.assign(document.createElement("audio"), { autoplay: true, srcObject: stream })
        this.audioHost.append(p.audioEl)
        this.#listen(p, stream)
      }
      this.#changed()
    }
    pc.onconnectionstatechange = () => pc.connectionState === "failed" && this.#drop(id)
    this.#changed()
    return p
  }

  // "perfect negotiation" pattern
  async #negotiate(p, { description, candidate }) {
    const { pc } = p
    try {
      if (description) {
        const collision = description.type === "offer" && (p.making || pc.signalingState !== "stable")
        if (collision && !p.polite) return
        await pc.setRemoteDescription(description)
        if (description.type === "offer") {
          await pc.setLocalDescription()
          this.#send(p.id, { description: pc.localDescription })
        }
      } else {
        await pc.addIceCandidate(candidate).catch(() => {})
      }
    } catch (e) { console.warn("voice signaling", e) }
  }

  #drop(id) {
    const p = this.peers.get(id)
    if (!p) return
    p.pc?.close()
    p.audioEl?.remove()
    this.peers.delete(id)
    this.watching.delete(id)
    this.#changed()
  }

  #send(to, payload) { this.channel?.perform("signal", { to, payload }) }

  #changed() { this.dispatchEvent(new Event("change")) }

  // Speaking detection: poll an analyser per mic stream.
  #listen(p, stream) {
    const analyser = this.ctx.createAnalyser()
    analyser.fftSize = 512
    this.ctx.createMediaStreamSource(stream).connect(analyser)
    p.analyser = analyser
    p.buf = new Uint8Array(analyser.fftSize)
    this.meter ||= setInterval(() => this.#meter(), 100)
  }

  #meter() {
    let changed = false
    for (const p of this.participants) {
      if (!p.analyser) continue
      p.analyser.getByteTimeDomainData(p.buf)
      let sum = 0
      for (const v of p.buf) sum += ((v - 128) / 128) ** 2
      const on = !p.muted && Math.sqrt(sum / p.buf.length) > 0.03
      if (on) p.hold = Date.now() + 300
      const speaking = on || (p.hold || 0) > Date.now()
      if (speaking !== p.speaking) { p.speaking = speaking; changed = true }
    }
    if (changed) this.dispatchEvent(new Event("speaking"))
  }

  // Fake roster so the UI can be judged without a second person.
  #startDemo() {
    const names = [ "Maya Costa", "Theo Lima", "Ana Ribeiro" ]
    names.forEach((name, i) => this.peers.set("demo" + i, this.#participant("demo" + i, { id: 100 + i, name, avatar: null })))
    this.peers.get("demo1").muted = true
    const ana = this.peers.get("demo2")
    const canvas = Object.assign(document.createElement("canvas"), { width: 1280, height: 720 })
    const g = canvas.getContext("2d")
    let t = 0
    this.demoDraw = () => {
      t++
      g.fillStyle = "#1e1e2e"; g.fillRect(0, 0, 1280, 720)
      g.fillStyle = "#313244"; g.fillRect(0, 0, 1280, 44)
      g.font = "20px monospace"
      for (let i = 0; i < 18; i++) {
        g.fillStyle = [ "#89b4fa", "#a6e3a1", "#f9e2af", "#cba6f7" ][(i + (t >> 5)) % 4]
        g.fillText(`def render_${i}(state) # ` + "█".repeat((i * 7 + t) % 24), 40, 90 + i * 32)
      }
      g.fillStyle = "#f38ba8"; g.beginPath(); g.arc(1100, 120 + 40 * Math.sin(t / 15), 24, 0, 7); g.fill()
    }
    this.demoDraw()
    ana.screen = canvas.captureStream(15)
    this.demoTimer = setInterval(() => {
      this.demoDraw()
      const speaker = [ "demo0", "demo2", null, "demo0" ][Math.floor(Date.now() / 2500) % 4]
      let changed = false
      for (const [ id, p ] of this.peers) {
        const on = id === speaker && !p.muted
        if (on !== p.speaking) { p.speaking = on; changed = true }
      }
      if (changed) this.dispatchEvent(new Event("speaking"))
    }, 100)
  }
}

export default new VoiceCall()
