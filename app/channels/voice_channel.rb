# WebRTC signaling relay for per-room voice/screen-share calls (mesh topology).
# Payloads are opaque to the server; clients address each other by a per-tab peer id.
# ponytail: mesh P2P, fine for ~6 people; add an SFU (LiveKit) beyond that.
class VoiceChannel < RoomChannel
  def subscribed
    super
    @peer_id = params[:peer_id].to_s.first(64)
    transmit event: "self", user: user_attributes if @room
  end

  def signal(data)
    broadcast_to @room, event: "signal", from: @peer_id, to: data["to"].to_s.first(64),
      user: user_attributes, payload: data["payload"]
  end

  def unsubscribed
    broadcast_to @room, event: "leave", from: @peer_id if @room
  end

  private
    def user_attributes
      current_user.slice(:id, :name).merge(avatar: avatar_path)
    end

    def avatar_path
      Rails.application.routes.url_helpers.user_avatar_path(current_user.avatar_token, v: current_user.updated_at.to_fs(:number))
    end
end
