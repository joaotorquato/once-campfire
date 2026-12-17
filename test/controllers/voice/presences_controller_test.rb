require "test_helper"

class Voice::PresencesControllerTest < ActionDispatch::IntegrationTest
  include VoiceTestHelper

  setup { sign_in :jz }

  test "lists who is in the call of each of the user's rooms and subscribes to their voice streams" do
    with_voice_configured do
      room = rooms(:designers)
      Voice.stubs(:participants_by_room).returns Voice.room_name(room) => [ participant(user_id: users(:jason).id, name: "Jason") ]

      get voice_presence_url

      assert_response :success
      assert_select "turbo-frame#voice_presence"
      assert_select "turbo-cable-stream-source", minimum: 1
      assert_select "turbo-stream[action=replace][target=?]", ActionView::RecordIdentifier.dom_id(room, :voice_presence)
      assert_match "1 in voice", response.body
    end
  end

  test "direct rooms are left out" do
    with_voice_configured do
      sign_in :david
      Voice.stubs(:participants_by_room).returns({})
      direct = users(:david).rooms.find(&:direct?)

      get voice_presence_url

      assert direct, "the fixtures should give David a direct room"
      names = css_select("turbo-cable-stream-source").map { Turbo::StreamsChannel.verified_stream_name(it["signed-stream-name"]) }
      assert names.none? { it.include?(direct.to_gid_param) }
      assert names.any? { it.include?(rooms(:designers).to_gid_param) }
    end
  end

  test "rooms nobody is calling in render no presence" do
    with_voice_configured do
      Voice.stubs(:participants_by_room).returns({})

      get voice_presence_url

      assert_response :success
      assert_select "turbo-stream", count: 0
    end
  end
  test "the sidebar has no voice button when voice isn't configured" do
    with_voice_unconfigured do
      get user_sidebar_url

      assert_select ".room-row__voice", 0
      assert_select "turbo-frame#voice_presence", 0
    end
  end

  test "the sidebar has a voice button for each shared room when voice is configured" do
    with_voice_configured do
      get user_sidebar_url

      assert_select ".room-row__voice[data-action='voice-join#toggle']"
      assert_select "turbo-frame#voice_presence[src='#{voice_presence_path}']"
    end
  end

end
