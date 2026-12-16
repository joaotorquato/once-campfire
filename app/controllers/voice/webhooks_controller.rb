# LiveKit calls this when someone joins/leaves a room or starts/stops sharing.
# We re-read who is in the room and push it to everyone who can see it in the sidebar.
class Voice::WebhooksController < ApplicationController
  allow_unauthenticated_access
  skip_forgery_protection

  def create
    body = request.raw_post
    Voice.verify_webhook!(request.headers["Authorization"], body)

    if (room = Room.find_by(id: Voice.room_id(JSON.parse(body).dig("room", "name").to_s)))
      Voice::Presence.broadcast(room)
    end
    head :ok
  rescue JWT::DecodeError
    head :unauthorized
  end
end
