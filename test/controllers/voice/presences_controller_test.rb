require "test_helper"

class Voice::PresencesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "lists who is in voice in each shared room, and leaves direct rooms out" do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://livekit.test:7880")
    name = Voice.room_name(rooms(:designers))
    stub_request(:post, %r{/ListRooms}).to_return(body: { rooms: [ { name: name, num_participants: 1 } ] }.to_json)
    stub_request(:post, %r{/ListParticipants}).to_return(body: { participants: [
      { identity: "u1-a", name: users(:jason).name, metadata: { id: users(:jason).id }.to_json, tracks: [] } ] }.to_json)

    get voice_presence_url

    assert_response :success
    assert_select "turbo-stream[action=replace][target=#{dom_id(rooms(:designers), :voice_presence)}]"
    assert_select "turbo-cable-stream-source", count: users(:david).rooms.reject(&:direct?).size
    assert_select "turbo-cable-stream-source[signed-stream-name]" do |sources|
      direct_streams = users(:david).rooms.select(&:direct?).map { Turbo::StreamsChannel.signed_stream_name([ it, :voice ]) }
      assert_empty sources.map { it["signed-stream-name"] } & direct_streams
    end
  end

  test "the sidebar has no voice button when voice isn't configured" do
    assert_not Voice.enabled?

    get user_sidebar_url

    assert_select ".room-row__voice", 0
    assert_select "turbo-frame#voice_presence", 0
  end

  test "the sidebar has a voice button for each shared room when voice is configured" do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://livekit.test:7880")

    get user_sidebar_url

    assert_select ".room-row__voice[data-action='voice-join#toggle']"
    assert_select "turbo-frame#voice_presence[src='#{voice_presence_path}']"
  end
end
