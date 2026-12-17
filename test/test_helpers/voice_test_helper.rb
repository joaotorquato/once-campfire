module VoiceTestHelper
  VOICE_KEY = "testkey"
  VOICE_SECRET = "test-secret-that-is-long-enough-for-hs256-0123456789"
  VOICE_URL = "ws://livekit.test:7880"

  def with_voice_configured(key: VOICE_KEY, secret: VOICE_SECRET, url: VOICE_URL)
    with_voice_env "LIVEKIT_API_KEY" => key, "LIVEKIT_API_SECRET" => secret, "LIVEKIT_URL" => url, "LIVEKIT_INTERNAL_URL" => nil do
      yield
    end
  end

  def with_voice_unconfigured(&)
    with_voice_env("LIVEKIT_API_KEY" => nil, "LIVEKIT_API_SECRET" => nil, "LIVEKIT_URL" => nil, "LIVEKIT_INTERNAL_URL" => nil, &)
  end

  # A request LiveKit would sign to call the webhook: JWT with the SHA-256 of the body.
  def livekit_webhook_headers(body, secret: VOICE_SECRET, key: VOICE_KEY)
    claims = { iss: key, nbf: Time.now.to_i, exp: 5.minutes.from_now.to_i, sha256: Base64.strict_encode64(Digest::SHA256.digest(body)) }
    { "Authorization" => JWT.encode(claims, secret, "HS256"), "Content-Type" => "application/webhook+json" }
  end

  def participant(user_id:, name: "Someone", sharing: false)
    { identity: "u#{user_id}-abc", user_id: user_id, name: name, avatar: "/a", color: "#fff", sharing: sharing }
  end

  private
    def with_voice_env(values)
      previous = values.keys.index_with { ENV[it] }
      values.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
      yield
    ensure
      previous.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    end
end
