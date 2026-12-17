require "test_helper"

class Rooms::VoicesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "a member gets a token for the room's call" do
    with_voice do
      post room_voice_url(rooms(:designers)), as: :json

      assert_response :success
      assert_equal Voice.url, response.parsed_body["url"]
      claims, = JWT.decode(response.parsed_body["token"], Voice.api_secret, true, algorithm: "HS256")
      assert_equal Voice.room_name(rooms(:designers)), claims.dig("video", "room")
    end
  end

  test "someone who isn't in the room gets nothing" do
    with_voice do
      post room_voice_url(rooms(:david_and_jason)), as: :json
      assert_response :success

      sign_in :kevin
      post room_voice_url(rooms(:david_and_jason)), as: :json
      assert_response :not_found
    end
  end

  test "without voice configured the server says it's unavailable" do
    assert_not Voice.enabled?

    post room_voice_url(rooms(:designers)), as: :json

    assert_response :service_unavailable
  end

  private
    def with_voice
      Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "wss://voice.test")
      yield
    end
end
