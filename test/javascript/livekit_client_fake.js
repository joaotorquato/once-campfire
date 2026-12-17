// Stands in for livekit-client in system tests (config/importmap.rb), so the call UI can be driven without a LiveKit
// server or a microphone. window.__livekit lets a test change what the fake does and send it events:
//   denyMicrophone, rooms, disconnects, join(person), leave(identity), emit(event, ...args)
const events = {
  ParticipantConnected: "participantConnected", ParticipantDisconnected: "participantDisconnected",
  TrackPublished: "trackPublished", TrackUnpublished: "trackUnpublished", TrackSubscribed: "trackSubscribed",
  TrackUnsubscribed: "trackUnsubscribed", LocalTrackPublished: "localTrackPublished", LocalTrackUnpublished: "localTrackUnpublished",
  TrackMuted: "trackMuted", TrackUnmuted: "trackUnmuted", ActiveSpeakersChanged: "activeSpeakersChanged",
  Reconnecting: "reconnecting", Reconnected: "reconnected", Disconnected: "disconnected"
}

export const RoomEvent = events
export const DisconnectReason = { CLIENT_INITIATED: 1, PARTICIPANT_REMOVED: 4 }
export const Track = {
  Source: { Microphone: "microphone", ScreenShare: "screen_share", ScreenShareAudio: "screen_share_audio" },
  Kind: { Audio: "audio", Video: "video" }
}

const control = window.__livekit = {
  denyMicrophone: false,
  rooms: [],
  disconnects: 0,
  subscriptions: [],   // { identity, source, on } for every setSubscribed call on a remote track
  get room() { return this.rooms.at(-1) },
  join(person) { return control.room.addRemote(person) },
  leave(identity) { return control.room.removeRemote(identity) },
  emit(event, ...args) { control.room.emit(events[event], ...args) }
}

class Participant {
  constructor({ identity, name, metadata }, room) {
    Object.assign(this, { identity, name, metadata: typeof metadata === "string" ? metadata : JSON.stringify(metadata || {}) })
    this.room = room
    this.trackPublications = new Map()
    this.isMicrophoneEnabled = false
  }

  publish(source) {
    const identity = this.identity
    const pub = { source, setSubscribed: on => control.subscriptions.push({ identity, source, on }) }
    this.trackPublications.set(source, pub)
    return pub
  }
}

class LocalParticipant extends Participant {
  async setMicrophoneEnabled(on) {
    if (on && control.denyMicrophone) throw Object.assign(new Error("Permission denied"), { name: "NotAllowedError" })
    this.isMicrophoneEnabled = on
  }
  async setScreenShareEnabled() {}
}

export class Room {
  handlers = {}
  remoteParticipants = new Map()

  constructor() { control.rooms.push(this) }

  on(event, handler) { (this.handlers[event] ||= []).push(handler); return this }
  emit(event, ...args) { (this.handlers[event] || []).forEach(handler => handler(...args)) }

  // The token is what the app got from its server: its subject and metadata are who this participant is.
  async connect(url, token) {
    const claims = JSON.parse(atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")))
    this.url = url
    this.localParticipant = new LocalParticipant({ identity: claims.sub, name: claims.name, metadata: claims.metadata }, this)
  }

  addRemote(person) {
    const participant = new Participant(person, this)
    participant.publish(Track.Source.Microphone)
    this.remoteParticipants.set(participant.identity, participant)
    this.emit(events.ParticipantConnected, participant)
    return participant
  }

  removeRemote(identity) {
    const participant = this.remoteParticipants.get(identity)
    this.remoteParticipants.delete(identity)
    this.emit(events.ParticipantDisconnected, participant)
  }

  startAudio() { return Promise.resolve() }

  async disconnect() {
    control.disconnects++
    this.emit(events.Disconnected, DisconnectReason.CLIENT_INITIATED)
  }
}
