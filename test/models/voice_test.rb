require "test_helper"

class VoiceTest < ActiveSupport::TestCase
  setup do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://livekit.test:7880")
  end

  test "the server API gives up quickly when LiveKit doesn't answer" do
    Net::HTTP.expects(:start).with("livekit.test", 7880, has_entries(open_timeout: Voice::API_TIMEOUT, read_timeout: Voice::API_TIMEOUT)).raises(Net::OpenTimeout)

    assert_equal({}, Voice.participants_by_room)
    assert_operator Voice::API_TIMEOUT, :<=, 3
  end

  test "rooms with nobody in voice show empty when LiveKit is down" do
    stub_request(:post, %r{livekit.test}).to_raise(Errno::ECONNREFUSED)

    assert_equal({ rooms(:designers).id => [] }, Voice::Presence.for_rooms([ rooms(:designers) ]))
  end

  test "presence counts a person with several tabs open once" do
    stub_participants rooms(:designers), [ participant(users(:david), "a"), participant(users(:david), "b"), participant(users(:jason), "c") ]

    people = Voice::Presence.for_rooms([ rooms(:designers) ])[rooms(:designers).id]

    assert_equal [ users(:david).id, users(:jason).id ], people.map { it[:user_id] }
  end

  test "presence tells who shares their screen" do
    stub_participants rooms(:designers), [ participant(users(:david), "a", sharing: true) ]

    assert Voice::Presence.for_rooms([ rooms(:designers) ])[rooms(:designers).id].first[:sharing]
  end

  test "without configuration there is no presence and no call to LiveKit" do
    Voice.unstub(:api_key)
    Voice.stubs(:api_key).returns(nil)

    assert_not Voice.enabled?
    assert_equal({}, Voice::Presence.for_rooms([ rooms(:designers) ]))
  end

  test "a join token is for this room and this person" do
    claims, = JWT.decode(Voice.join_token(users(:david), rooms(:designers)), Voice.api_secret, true, algorithm: "HS256")

    assert_equal Voice.room_name(rooms(:designers)), claims.dig("video", "room")
    assert_equal users(:david).id, JSON.parse(claims["metadata"])["id"]
    assert_equal users(:david).name, claims["name"]
  end

  private
    def participant(user, tab, sharing: false)
      { identity: "u#{user.id}-#{tab}", name: user.name, metadata: { id: user.id }.to_json,
        tracks: sharing ? [ { source: "SCREEN_SHARE" } ] : [] }
    end

    def stub_participants(room, participants)
      name = Voice.room_name(room)
      stub_request(:post, %r{/ListRooms}).to_return(body: { rooms: [ { name: name, num_participants: participants.size } ] }.to_json)
      stub_request(:post, %r{/ListParticipants}).to_return(body: { participants: participants }.to_json)
    end
end
