require "test_helper"

class VoiceTest < ActiveSupport::TestCase
  include VoiceTestHelper

  test "enabled only when URL, key and secret are all set" do
    with_voice_configured { assert Voice.enabled? }
    with_voice_configured(url: "") { assert_not Voice.enabled? }
    with_voice_configured(key: "") { assert_not Voice.enabled? }
    with_voice_configured(secret: "") { assert_not Voice.enabled? }
    with_voice_unconfigured { assert_not Voice.enabled? }
  end

  test "room name and room id are inverses, and ignore names that are not ours" do
    room = rooms(:designers)

    assert_equal "campfire-room-#{room.id}", Voice.room_name(room)
    assert_equal room.id.to_s, Voice.room_id(Voice.room_name(room))
    assert_nil Voice.room_id("someone-elses-room-1")
    assert_nil Voice.room_id("campfire-room-1-extra")
  end

  test "internal URL falls back to the public one over http(s)" do
    with_voice_configured(url: "wss://calls.example.com") { assert_equal "https://calls.example.com", Voice.internal_url }
    with_voice_configured(url: "ws://livekit.test:7880") { assert_equal "http://livekit.test:7880", Voice.internal_url }
  end

  test "join token is signed for this room, lets the user publish and subscribe, and expires in six hours" do
    with_voice_configured do
      user, room = users(:david), rooms(:designers)
      claims, = JWT.decode(Voice.join_token(user, room), VoiceTestHelper::VOICE_SECRET, true, algorithm: "HS256")

      assert_equal VoiceTestHelper::VOICE_KEY, claims["iss"]
      assert_equal user.name, claims["name"]
      assert_equal user.id, JSON.parse(claims["metadata"])["id"]
      assert_equal "campfire-room-#{room.id}", claims.dig("video", "room")
      assert claims.dig("video", "roomJoin")
      assert claims.dig("video", "canPublish")
      assert claims.dig("video", "canSubscribe")
      assert_in_delta 6.hours.to_i, claims["exp"] - claims["nbf"], 5
    end
  end

  test "the same person gets a different identity on each join, so a second tab does not kick the first" do
    with_voice_configured do
      subs = 2.times.map { JWT.decode(Voice.join_token(users(:david), rooms(:designers)), VoiceTestHelper::VOICE_SECRET, true, algorithm: "HS256").first["sub"] }

      assert_equal 2, subs.uniq.size
      assert subs.all? { it.start_with?("u#{users(:david).id}-") }
    end
  end

  test "webhook verification accepts a valid signature" do
    with_voice_configured do
      body = { event: "participant_joined" }.to_json
      assert Voice.verify_webhook!(livekit_webhook_headers(body)["Authorization"], body)
    end
  end

  test "webhook verification rejects a wrong secret, a tampered body, a wrong issuer and a missing header" do
    with_voice_configured do
      body = { event: "participant_joined" }.to_json

      assert_raises(JWT::DecodeError) { Voice.verify_webhook!(livekit_webhook_headers(body, secret: "another-secret-that-is-long-enough-0123456789")["Authorization"], body) }
      assert_raises(JWT::DecodeError) { Voice.verify_webhook!(livekit_webhook_headers(body)["Authorization"], body + " ") }
      assert_raises(JWT::DecodeError) { Voice.verify_webhook!(livekit_webhook_headers(body, key: "other")["Authorization"], body) }
      assert_raises(JWT::DecodeError) { Voice.verify_webhook!(nil, body) }
    end
  end

  test "participants are read from LiveKit and flag who is sharing a screen" do
    with_voice_configured do
      stub_request(:post, "http://livekit.test:7880/twirp/livekit.RoomService/ListParticipants").to_return \
        body: { participants: [
          { identity: "u1-a", name: "David", metadata: { id: 1, avatar: "/a", color: "#111" }.to_json, tracks: [ { source: "MICROPHONE" } ] },
          { identity: "u2-b", name: "Jason", metadata: { id: 2 }.to_json, tracks: [ { source: "MICROPHONE" }, { source: "SCREEN_SHARE" } ] }
        ] }.to_json

      david, jason = Voice.participants("campfire-room-1")

      assert_equal({ user_id: 1, name: "David", sharing: false }, david.slice(:user_id, :name, :sharing))
      assert_equal({ user_id: 2, name: "Jason", sharing: true }, jason.slice(:user_id, :name, :sharing))
    end
  end

  test "participants by room lists only rooms with someone connected" do
    with_voice_configured do
      stub_request(:post, "http://livekit.test:7880/twirp/livekit.RoomService/ListRooms").to_return \
        body: { rooms: [ { name: "campfire-room-1", num_participants: 1 }, { name: "campfire-room-2", num_participants: 0 } ] }.to_json
      stub_request(:post, "http://livekit.test:7880/twirp/livekit.RoomService/ListParticipants").to_return \
        body: { participants: [ { identity: "u1-a", name: "David", metadata: { id: 1 }.to_json, tracks: [] } ] }.to_json

      by_room = Voice.participants_by_room

      assert_equal [ "campfire-room-1" ], by_room.keys
      assert_equal 1, by_room["campfire-room-1"].size
    end
  end

  test "a LiveKit that is down or answers with an error means nobody is in a call, not an exception" do
    with_voice_configured do
      stub_request(:post, %r{livekit.test}).to_timeout
      assert_equal [], Voice.participants("campfire-room-1")

      stub_request(:post, %r{livekit.test}).to_return status: 500, body: "boom"
      assert_equal({}, Voice.participants_by_room)
    end
  end
  test "the server API gives up quickly when LiveKit doesn't answer" do
    with_voice_configured do
      Net::HTTP.expects(:start).with("livekit.test", 7880, has_entries(open_timeout: Voice::API_TIMEOUT, read_timeout: Voice::API_TIMEOUT)).raises(Net::OpenTimeout)

      assert_equal({}, Voice.participants_by_room)
      assert_operator Voice::API_TIMEOUT, :<=, 3
    end
  end

  test "rooms with nobody in voice show empty when LiveKit is down" do
    with_voice_configured do
      stub_request(:post, %r{livekit.test}).to_raise(Errno::ECONNREFUSED)

      assert_equal({ rooms(:designers).id => [] }, Voice::Presence.for_rooms([ rooms(:designers) ]))
    end
  end

end
