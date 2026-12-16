# Who is connected to which room's call, rendered into the sidebar and kept live via Turbo Streams.
module Voice::Presence
  extend self

  def for_rooms(rooms)
    return fake(rooms) if ENV["VOICE_FAKE_PRESENCE"] # prototype only: judge the sidebar UI without real calls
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
    def fake(rooms)
      crowds = [ [ "Maya Costa", "Theo Lima", "Ana Ribeiro" ], [], [ "Bruno Alves", "Carla Dias" ], [ "Dev" ] ]
      rooms.each_with_index.to_h do |room, i|
        [ room.id, crowds[i % crowds.size].each_with_index.map { |n, j| { identity: n, user_id: 10 + i * 5 + j, name: n, avatar: nil, sharing: i.zero? && j == 2 } } ]
      end
    end

    # One person with several tabs open counts once.
    def dedupe(people) = Array(people).uniq { it[:user_id] }
end
