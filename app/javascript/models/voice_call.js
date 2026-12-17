import { post } from "@rails/request.js"
import { DisconnectReason, Room, RoomEvent, Track } from "livekit-client"

const { Microphone, ScreenShare, ScreenShareAudio } = Track.Source
const isScreen = pub => pub.source === ScreenShare || pub.source === ScreenShareAudio

// One call at a time, shared by every page (Turbo navigation never reloads this module),
// so the call survives moving between rooms. Media goes through the LiveKit SFU.
// Views subscribe to "change" / "speaking" and read participants/watching.
// Screen shares are opt-in: their tracks are only subscribed while you watch them.
class VoiceCall extends EventTarget {
  roomId = null
  roomName = ""
  muted = false
  connecting = false
  reconnecting = false
  notice = null          // what the person should be told on screen (the dock shows it), instead of an alert()
  watching = new Set()
  #room = null
  #people = new Map()   // identity -> participant view-model

  get joined() { return this.roomId !== null }
  get me() { return this.#room && this.#people.get(this.#room.localParticipant.identity) }
  // Yourself first. The same person in a second tab is a second participant in the call, but not someone else to show.
  get participants() {
    const me = this.me
    return me ? [ me, ...[ ...this.#people.values() ].filter(p => p !== me && !this.#isMe(p.raw)) ] : []
  }
  // Phones don't offer screen capture, and a share button that always fails is worse than none.
  get canShare() { return !!navigator.mediaDevices?.getDisplayMedia }
  get sharing() { return !!this.me?.screen }

  async join(roomId, roomName) {
    if (this.joined) await this.leave()
    this.roomId = roomId
    this.roomName = roomName
    this.muted = false
    this.connecting = true
    this.reconnecting = false
    this.notice = null
    this.#changed()

    try {
      const response = await post(`/rooms/${roomId}/voice`, { responseKind: "json" })
      if (!response.ok) throw new Error("Voice is not available on this server")
      const { url, token } = await response.json

      const room = new Room({ adaptiveStream: true, dynacast: true })
      this.#room = room
      this.audioHost ||= Object.assign(document.createElement("div"), { hidden: true })
      document.body.append(this.audioHost)
      this.#bind(room)
      await room.connect(url, token, { autoSubscribe: false })
      room.remoteParticipants.forEach(p => this.#add(p))
      this.#add(room.localParticipant, true)
      await room.localParticipant.setMicrophoneEnabled(true)
      room.remoteParticipants.forEach(p => p.trackPublications.forEach(pub => this.#subscribe(pub, p.identity)))
      // iOS/Safari only allow audio after a gesture
      room.startAudio().catch(() => {})
    } catch (e) {
      console.error("voice join failed", e)
      const reason = e.name === "NotAllowedError" ? "The browser blocked the microphone. Allow it for this site and try again." : e.message
      await this.leave()
      this.tell(`Could not join voice: ${reason}`)
      return
    }
    this.connecting = false
    this.#changed()
  }

  tell(message) {
    this.notice = message
    this.#changed()
  }

  dismissNotice() {
    this.notice = null
    this.#changed()
  }

  async leave() {
    const room = this.#room
    this.#room = null
    this.roomId = null
    this.connecting = false
    this.reconnecting = false
    this.#people.clear()
    this.watching.clear()
    this.audioHost?.replaceChildren()
    if (document.fullscreenElement) document.exitFullscreen()
    this.#changed()
    await room?.disconnect()
  }

  async toggleMute() {
    this.muted = !this.muted
    await this.#room.localParticipant.setMicrophoneEnabled(!this.muted)
    this.#changed()
  }

  async toggleShare() {
    const local = this.#room.localParticipant
    try {
      await local.setScreenShareEnabled(!this.sharing, { audio: true })
    } catch { /* picker dismissed */ }
    if (!this.sharing) this.watching.delete(this.me.id)
    this.#refresh(local)
  }

  watch(id, on = true) {
    const p = this.#people.get(id)
    if (!p) return
    on ? this.watching.add(id) : this.watching.delete(id)
    p.raw.trackPublications.forEach(pub => isScreen(pub) && !p.self && pub.setSubscribed(on))
    this.#changed()
  }

  // The <video> for someone's screen; the element outlives re-renders so playback never restarts.
  video(p) {
    if (!p.screen) return null
    if (!p.videoEl) p.videoEl = Object.assign(document.createElement("video"), { autoplay: true, playsInline: true, muted: true })
    const track = p.screen.videoTrack
    if (track && p.videoEl.srcObject?.getVideoTracks()[0] !== track.mediaStreamTrack) track.attach(p.videoEl)
    return p.videoEl
  }

  fullscreen(el) {
    document.fullscreenElement ? document.exitFullscreen() : el.requestFullscreen?.()
  }

  // --- internals ---

  #bind(room) {
    room
      .on(RoomEvent.ParticipantConnected, p => this.#add(p))
      .on(RoomEvent.ParticipantDisconnected, p => { this.#people.delete(p.identity); this.watching.delete(p.identity); this.#changed() })
      .on(RoomEvent.TrackPublished, (pub, p) => { this.#subscribe(pub, p.identity); this.#refresh(p) })
      .on(RoomEvent.TrackUnpublished, (pub, p) => { if (isScreen(pub)) this.watching.delete(p.identity); this.#refresh(p) })
      .on(RoomEvent.TrackSubscribed, (track, pub, p) => this.#subscribed(track, pub, p))
      .on(RoomEvent.TrackUnsubscribed, (track, pub, p) => {
        const els = track.detach()
        if (track.kind === Track.Kind.Audio) els.forEach(el => el.remove())
        this.#refresh(p)
      })
      .on(RoomEvent.LocalTrackPublished, (pub, p) => this.#refresh(p))
      .on(RoomEvent.LocalTrackUnpublished, (pub, p) => this.#refresh(p))
      .on(RoomEvent.TrackMuted, (pub, p) => this.#refresh(p))
      .on(RoomEvent.TrackUnmuted, (pub, p) => this.#refresh(p))
      .on(RoomEvent.ActiveSpeakersChanged, speakers => this.#speaking(speakers))
      .on(RoomEvent.Reconnecting, () => { this.reconnecting = true; this.#changed() })
      .on(RoomEvent.Reconnected, () => { this.reconnecting = false; this.#changed() })
      .on(RoomEvent.Disconnected, reason => {
        if (this.#room !== room) return
        // The server took us out (the membership of the room was revoked): say so, rather than just vanishing
        const removed = reason === DisconnectReason.PARTICIPANT_REMOVED
        this.leave().then(() => removed && this.tell("You were removed from the call because you're no longer in this room."))
      })
  }

  #isMe(raw) {
    const mine = this.#room && JSON.parse(this.#room.localParticipant.metadata || "{}").id
    return !!mine && raw !== this.#room.localParticipant && JSON.parse(raw.metadata || "{}").id === mine
  }

  // Voice tracks are always subscribed (not your own, from another tab: it would be your voice back, late); screen shares only when watched.
  #subscribe(pub, identity) {
    const raw = this.#people.get(identity)?.raw || this.#room?.remoteParticipants.get(identity)
    if (raw && this.#isMe(raw)) return
    if (pub.source === Microphone) pub.setSubscribed(true)
    else if (isScreen(pub)) pub.setSubscribed(this.watching.has(identity))
  }

  #subscribed(track, pub, participant) {
    if (track.kind === Track.Kind.Audio) this.audioHost.append(track.attach())
    this.#refresh(participant)
  }

  #add(raw, self = false) {
    if (!this.#people.has(raw.identity)) this.#people.set(raw.identity, { id: raw.identity, self, raw, speaking: false })
    raw.trackPublications.forEach(pub => this.#subscribe(pub, raw.identity))
    this.#refresh(raw)
  }

  // Derive the view-model fields from the SDK participant.
  #refresh(raw) {
    const p = this.#people.get(raw.identity)
    if (!p) return
    const meta = JSON.parse(raw.metadata || "{}")
    p.user = { id: meta.id, name: raw.name || "Someone", avatar: meta.avatar, color: meta.color }
    p.muted = !raw.isMicrophoneEnabled
    p.screen = [ ...raw.trackPublications.values() ].find(pub => pub.source === ScreenShare) || null
    if (!p.screen) p.videoEl = null
    this.#changed()
  }

  #speaking(speakers) {
    const on = new Set(speakers.map(s => s.identity))
    let changed = false
    for (const p of this.#people.values()) {
      const speaking = on.has(p.id) && !p.muted
      if (speaking !== p.speaking) { p.speaking = speaking; changed = true }
    }
    if (changed) this.dispatchEvent(new Event("speaking"))
  }

  #changed() { this.dispatchEvent(new Event("change")) }
}

export default new VoiceCall()
