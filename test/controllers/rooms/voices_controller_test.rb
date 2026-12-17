require "test_helper"

class Rooms::VoicesControllerTest < ActionDispatch::IntegrationTest
  include VoiceTestHelper

  setup { @room = rooms(:designers) }

  test "a member gets the URL and a token for the room's call" do
    with_voice_configured do
      sign_in :jz
      post room_voice_url(@room)

      assert_response :success
      body = response.parsed_body
      assert_equal VoiceTestHelper::VOICE_URL, body["url"]
      claims, = JWT.decode(body["token"], VoiceTestHelper::VOICE_SECRET, true, algorithm: "HS256")
      assert_equal "campfire-room-#{@room.id}", claims.dig("video", "room")
    end
  end

  test "someone who is not a member of the room cannot join its call" do
    with_voice_configured do
      sign_in :kevin
      @room.memberships.where(user: users(:kevin)).destroy_all

      assert_raises(ActiveRecord::RecordNotFound) { post room_voice_url(@room) }
    end
  end

  test "signed out visitors are sent to sign in" do
    with_voice_configured do
      post room_voice_url(@room)

      assert_redirected_to new_session_url
    end
  end

  test "without LiveKit configured the call is unavailable" do
    with_voice_unconfigured do
      sign_in :jz
      post room_voice_url(@room)

      assert_response :service_unavailable
    end
  end
end
