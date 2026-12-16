import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

const ICE = { iceServers: [ { urls: "stun:stun.l.google.com:19302" } ] }

// Mesh WebRTC call for the current room. Signaling goes through VoiceChannel.
export default class extends Controller {
  static targets = [ "join", "controls", "peers", "share", "mute" ]

  disconnect() { this.leave() }

  async join() {
    try {
      this.mic = await navigator.mediaDevices.getUserMedia({ audio: true })
    } catch (e) {
      return alert("Microphone unavailable: " + e.message)
    }
    this.id = crypto.randomUUID()
    this.peers = new Map()
    this.channel = await cable.subscribeTo(
      { channel: "VoiceChannel", room_id: Current.room.id, peer_id: this.id },
      { received: this.#received.bind(this) }
    )
    this.#send("*", { hello: true })
    this.#ui(true)
    this.#tile(this.id, "You", true)
  }

  leave() {
    this.channel?.unsubscribe()
    this.channel = null
    this.peers?.forEach(p => p.pc.close())
    this.peers = null
    this.mic?.getTracks().forEach(t => t.stop())
    this.screen?.getTracks().forEach(t => t.stop())
    this.mic = this.screen = null
    if (this.hasPeersTarget) this.peersTarget.replaceChildren()
    if (this.hasJoinTarget) this.#ui(false)
  }

  toggleMute() {
    const track = this.mic.getAudioTracks()[0]
    track.enabled = !track.enabled
    this.muteTarget.textContent = track.enabled ? "Mute" : "Unmute"
  }

  async toggleShare() {
    if (this.screen) return this.#stopShare()
    try {
      this.screen = await navigator.mediaDevices.getDisplayMedia({ video: true, audio: true })
    } catch { return }
    this.screen.getVideoTracks()[0].onended = () => this.#stopShare()
    this.shareTarget.textContent = "Stop sharing"
    this.#tile(this.id, "You", true).querySelector("video").srcObject = this.screen
    this.peers.forEach((p, id) => this.#addScreen(p, id))
  }

  #stopShare() {
    this.screen?.getTracks().forEach(t => t.stop())
    this.peers.forEach(p => p.senders.forEach(s => p.pc.removeTrack(s)) || (p.senders = []))
    this.screen = null
    this.shareTarget.textContent = "Share screen"
    this.#tile(this.id, "You", true).querySelector("video").srcObject = null
    // renegotiation is triggered by removeTrack via onnegotiationneeded
  }

  #addScreen(p, id) {
    this.screen.getTracks().forEach(t => p.senders.push(p.pc.addTrack(t, this.screen)))
  }

  #received({ event, from, to, user, payload }) {
    if (!this.channel || from === this.id) return
    if (event === "leave") return this.#drop(from)
    if (to !== "*" && to !== this.id) return
    if (payload.hello) {
      // newcomer: we (existing peer) initiate the connection
      this.#peer(from, user, true)
    } else {
      this.#handle(from, user, payload)
    }
  }

  #peer(id, user, initiator) {
    if (this.peers.has(id)) return this.peers.get(id)
    const pc = new RTCPeerConnection(ICE)
    const p = { pc, senders: [], polite: !initiator, making: false }
    this.peers.set(id, p)
    this.mic.getTracks().forEach(t => pc.addTrack(t, this.mic))
    if (this.screen) this.#addScreen(p, id)
    pc.onicecandidate = e => e.candidate && this.#send(id, { candidate: e.candidate })
    pc.onnegotiationneeded = async () => {
      try {
        p.making = true
        await pc.setLocalDescription()
        this.#send(id, { description: pc.localDescription })
      } finally { p.making = false }
    }
    pc.ontrack = ({ track, streams: [ stream ] }) => {
      const tile = this.#tile(id, user.name, false)
      tile.querySelector("video").srcObject = stream
      stream.onremovetrack = () => stream.getTracks().length || this.#refresh(tile)
    }
    pc.onconnectionstatechange = () => pc.connectionState === "failed" && this.#drop(id)
    this.#tile(id, user.name, false)
    return p
  }

  // "perfect negotiation" pattern
  async #handle(from, user, { description, candidate }) {
    const p = this.#peer(from, user, false)
    const { pc } = p
    try {
      if (description) {
        const collision = description.type === "offer" && (p.making || pc.signalingState !== "stable")
        if (collision && !p.polite) return
        await pc.setRemoteDescription(description)
        if (description.type === "offer") {
          await pc.setLocalDescription()
          this.#send(from, { description: pc.localDescription })
        }
      } else if (candidate) {
        await pc.addIceCandidate(candidate).catch(() => {})
      }
    } catch (e) { console.warn("voice signaling", e) }
  }

  #drop(id) {
    this.peers?.get(id)?.pc.close()
    this.peers?.delete(id)
    this.peersTarget.querySelector(`[data-peer="${id}"]`)?.remove()
  }

  #send(to, payload) { this.channel?.perform("signal", { to, payload }) }

  #tile(id, name, self) {
    let tile = this.peersTarget.querySelector(`[data-peer="${id}"]`)
    if (!tile) {
      tile = document.createElement("figure")
      tile.className = "voice__tile"
      tile.dataset.peer = id
      const video = document.createElement("video")
      video.autoplay = true
      video.playsInline = true
      video.muted = self // never play your own mic back
      const cap = document.createElement("figcaption")
      cap.textContent = name
      tile.append(video, cap)
      this.peersTarget.append(tile)
    }
    return tile
  }

  #refresh(tile) { const v = tile.querySelector("video"); v.srcObject = v.srcObject }

  #ui(inCall) {
    this.joinTarget.hidden = inCall
    this.controlsTarget.hidden = !inCall
    this.peersTarget.hidden = !inCall
  }
}
