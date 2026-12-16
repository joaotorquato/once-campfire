# Who is connected to which room's call, rendered into the sidebar and kept live via Turbo Streams.
module Voice::Presence
  extend self

  def for_rooms(rooms)
    return {} unless Voice.enabled?
    by_name = Voice.participants_by_room
    rooms.to_h { [ it.id, dedupe(by_name[Voice.room_name(it)]) ] }
  end

  def broadcast(room)
    people = dedupe(Voice.participants(Voice.room_name(room)))
    Turbo::StreamsChannel.broadcast_replace_to room, :voice, target: [ room, :voice_presence ],
      partial: "voice/presence", locals: { room: room, people: people }
  end

  private
    # One person with several tabs open counts once.
    def dedupe(people) = Array(people).uniq { it[:user_id] }
end
