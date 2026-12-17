require "test_helper"

class Voice::PresenceTest < ActiveSupport::TestCase
  include VoiceTestHelper, ActionCable::TestHelper

  setup { @room = rooms(:designers) }

  test "nobody is reported when voice is not configured" do
    with_voice_unconfigured { assert_equal({}, Voice::Presence.for_rooms([ @room ])) }
  end

  test "a person with several tabs open counts once" do
    with_voice_configured do
      Voice.stubs(:participants_by_room).returns Voice.room_name(@room) => [ participant(user_id: 1), participant(user_id: 1), participant(user_id: 2) ]

      people = Voice::Presence.for_rooms([ @room ])[@room.id]

      assert_equal [ 1, 2 ], people.map { it[:user_id] }
    end
  end

  test "rooms without a call get an empty list" do
    with_voice_configured do
      Voice.stubs(:participants_by_room).returns({})

      assert_equal [], Voice::Presence.for_rooms([ @room ])[@room.id]
    end
  end

  test "broadcast replaces the room's presence on its voice stream" do
    with_voice_configured do
      Voice.stubs(:participants).with(Voice.room_name(@room)).returns [ participant(user_id: users(:jason).id, name: "Jason", sharing: true) ]

      Voice::Presence.broadcast(@room)

      streams = ActionCable.server.pubsub.broadcasts("#{@room.to_gid_param}:voice").map { JSON.parse(it) }
      assert_equal 1, streams.size
      assert_match %(target="#{ActionView::RecordIdentifier.dom_id(@room, :voice_presence)}"), streams.first
      assert_match "1 in voice", streams.first
      assert_match "LIVE", streams.first
    end
  end
end
