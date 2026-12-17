require "net/http"

# LiveKit (SFU + TURN) integration: access tokens for clients, server API calls, webhook verification.
# Configure with LIVEKIT_URL (what browsers connect to), LIVEKIT_API_KEY and LIVEKIT_API_SECRET.
# LIVEKIT_INTERNAL_URL is how this app reaches LiveKit when it differs (e.g. http://livekit:7880 in Docker).
module Voice
  DEV_KEY = "devkey"
  DEV_SECRET = "campfire-dev-secret-change-me-0123456789"
  API_TIMEOUT = 2 # seconds

  class << self
    def api_key    = ENV["LIVEKIT_API_KEY"].presence    || (DEV_KEY if Rails.env.development?)
    def api_secret = ENV["LIVEKIT_API_SECRET"].presence || (DEV_SECRET if Rails.env.development?)
    def url        = ENV["LIVEKIT_URL"].presence        || ("ws://localhost:7880" if Rails.env.development?)
    def internal_url = ENV["LIVEKIT_INTERNAL_URL"].presence || url&.sub(/\Awss?/) { it == "wss" ? "https" : "http" }

    def enabled? = api_key && api_secret && url

    def room_name(room) = "campfire-room-#{room.id}"
    def room_id(name) = name[/\Acampfire-room-(\d+)\z/, 1]

    def join_token(user, room)
      sign sub: "u#{user.id}-#{SecureRandom.hex(3)}", name: user.name, ttl: 6.hours,
        metadata: { id: user.id, avatar: avatar_path(user), color: avatar_color(user) }.to_json,
        video: { roomJoin: true, room: room_name(room), canPublish: true, canSubscribe: true, canPublishData: false }
    end

    def verify_webhook!(authorization, body)
      claims, = JWT.decode(authorization.to_s, api_secret, true, algorithm: "HS256", iss: api_key, verify_iss: true)
      Base64.strict_encode64(Digest::SHA256.digest(body)) == claims["sha256"] or raise JWT::VerificationError
    end

    # { "campfire-room-1" => [participant, ...] } for rooms with someone connected
    def participants_by_room
      rooms = api("ListRooms", {}, video: { roomList: true })["rooms"] || []
      rooms.select { it["num_participants"].to_i > 0 }.to_h { [ it["name"], participants(it["name"]) ] }
    end

    def participants(room_name)
      api("ListParticipants", { room: room_name }, video: { roomAdmin: true, room: room_name })["participants"].to_a.map do |p|
        meta = JSON.parse(p["metadata"].presence || "{}")
        { identity: p["identity"], user_id: meta["id"], name: p["name"], avatar: meta["avatar"], color: meta["color"],
          sharing: p["tracks"].to_a.any? { it["source"] == "SCREEN_SHARE" } }
      end
    end

    # Tokens last six hours, so someone who loses the room (or the account) is taken out of its call by the server:
    # from one room, or from every call when +room_id+ is nil.
    def remove_user(user_id, room_id: nil)
      calls = room_id ? { "campfire-room-#{room_id}" => participants("campfire-room-#{room_id}") } : participants_by_room
      calls.each do |name, people|
        people.select { it[:user_id].to_i == user_id }.each do |person|
          api("RemoveParticipant", { room: name, identity: person[:identity] }, video: { roomAdmin: true, room: name })
        end
      end
    end

    private
      def avatar_path(user)
        Rails.application.routes.url_helpers.user_avatar_path(user.avatar_token, v: user.updated_at.to_fs(:number))
      end

      # Same color the app uses behind every user's avatar, so the call UI matches the rest of Campfire.
      def avatar_color(user) = Object.new.extend(Users::AvatarsHelper).avatar_background_color(user)

      def sign(sub:, ttl: 10.minutes, name: nil, metadata: nil, video:)
        now = Time.now.to_i
        JWT.encode({ iss: api_key, sub: sub, name: name, metadata: metadata, nbf: now, exp: now + ttl.to_i, video: video }.compact, api_secret, "HS256")
      end

      # LiveKit's server API is Twirp: JSON over POST. It's asked while rendering the sidebar, so a LiveKit that's down
      # or slow must give up quickly (Net::HTTP waits 60s by default) and leave the sidebar without voice presence.
      def api(method, payload, video:)
        uri = URI("#{internal_url}/twirp/livekit.RoomService/#{method}")
        headers = { "Content-Type" => "application/json", "Authorization" => "Bearer #{sign(sub: 'campfire', video: video)}" }
        res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
            open_timeout: API_TIMEOUT, read_timeout: API_TIMEOUT, write_timeout: API_TIMEOUT) do |http|
          http.post(uri.request_uri, payload.to_json, headers)
        end
        res.is_a?(Net::HTTPSuccess) ? JSON.parse(res.body) : {}
      rescue StandardError => e
        Rails.logger.warn "LiveKit #{method} failed: #{e.class}: #{e.message}"
        {}
      end
  end
end
