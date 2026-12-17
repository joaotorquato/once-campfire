require "test_helper"

class Voice::WebhooksControllerTest < ActionDispatch::IntegrationTest
  include VoiceTestHelper

  setup { @room = rooms(:designers) }

  test "a signed event refreshes who is in that room" do
    with_voice_configured do
      Voice::Presence.expects(:broadcast).with(@room)

      post voice_webhook_url, params: body_for(@room), headers: livekit_webhook_headers(body_for(@room))

      assert_response :ok
    end
  end

  test "an event with a wrong signature is rejected and refreshes nothing" do
    with_voice_configured do
      Voice::Presence.expects(:broadcast).never

      post voice_webhook_url, params: body_for(@room), headers: livekit_webhook_headers(body_for(@room), secret: "another-secret-that-is-long-enough-0123456789")

      assert_response :unauthorized
    end
  end

  test "an event without a signature is rejected" do
    with_voice_configured do
      Voice::Presence.expects(:broadcast).never

      post voice_webhook_url, params: body_for(@room), headers: { "Content-Type" => "application/webhook+json" }

      assert_response :unauthorized
    end
  end

  test "a signed event for a room we do not have is accepted and ignored" do
    with_voice_configured do
      Voice::Presence.expects(:broadcast).never
      body = { event: "participant_left", room: { name: "campfire-room-999999" } }.to_json

      post voice_webhook_url, params: body, headers: livekit_webhook_headers(body)

      assert_response :ok
    end
  end

  test "it needs no session, LiveKit is not signed in" do
    with_voice_configured do
      Voice::Presence.stubs(:broadcast)
      post voice_webhook_url, params: body_for(@room), headers: livekit_webhook_headers(body_for(@room))

      assert_response :ok
    end
  end

  test "an event whose body doesn't match its signature is refused" do
    with_voice_configured do
      tampered = body_for(rooms(:watercooler))
      Voice::Presence.expects(:broadcast).never

      post voice_webhook_url, params: tampered, headers: livekit_webhook_headers(body_for(@room))

      assert_response :unauthorized
    end
  end

  private
    def body_for(room) = { event: "participant_joined", room: { name: Voice.room_name(room) } }.to_json
end
