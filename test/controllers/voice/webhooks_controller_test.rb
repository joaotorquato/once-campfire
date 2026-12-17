require "test_helper"

class Voice::WebhooksControllerTest < ActionDispatch::IntegrationTest
  setup do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://livekit.test:7880")
    stub_request(:post, %r{/ListParticipants}).to_return(body: { participants: [] }.to_json)
    @room = rooms(:designers)
    @body = { event: "participant_joined", room: { name: Voice.room_name(@room) } }.to_json
  end

  test "a signed event updates who is in the room's call" do
    assert_turbo_stream_broadcasts [ @room, :voice ], count: 1 do
      post voice_webhook_url, params: @body, headers: { "Authorization" => signature(@body), "Content-Type" => "application/webhook+json" }
    end

    assert_response :success
    assert_rendered_turbo_stream_broadcast @room, :voice, action: "replace", target: [ @room, :voice_presence ]
  end

  test "an event signed with another secret is refused" do
    assert_no_turbo_stream_broadcasts [ @room, :voice ] do
      post voice_webhook_url, params: @body, headers: { "Authorization" => signature(@body, secret: "another-secret-another-secret-12"), "Content-Type" => "application/webhook+json" }
    end

    assert_response :unauthorized
  end

  test "an event whose body doesn't match its signature is refused" do
    tampered = { event: "participant_joined", room: { name: Voice.room_name(rooms(:watercooler)) } }.to_json

    assert_no_turbo_stream_broadcasts [ rooms(:watercooler), :voice ] do
      post voice_webhook_url, params: tampered, headers: { "Authorization" => signature(@body), "Content-Type" => "application/webhook+json" }
    end

    assert_response :unauthorized
  end

  test "an unsigned event is refused" do
    post voice_webhook_url, params: @body, headers: { "Content-Type" => "application/webhook+json" }

    assert_response :unauthorized
  end

  test "an event for a room that isn't ours is ignored" do
    body = { event: "participant_joined", room: { name: "somebody-else" } }.to_json

    post voice_webhook_url, params: body, headers: { "Authorization" => signature(body), "Content-Type" => "application/webhook+json" }

    assert_response :success
  end

  private
    def signature(body, secret: Voice.api_secret)
      JWT.encode({ iss: Voice.api_key, sha256: Base64.strict_encode64(Digest::SHA256.digest(body)), exp: 1.minute.from_now.to_i }, secret, "HS256")
    end
end
