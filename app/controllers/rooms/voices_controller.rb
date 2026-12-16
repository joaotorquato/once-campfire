# Issues a LiveKit access token so the current user can join this room's voice call.
class Rooms::VoicesController < ApplicationController
  include RoomScoped

  def create
    return head :service_unavailable unless Voice.enabled?
    render json: { url: Voice.url, token: Voice.join_token(Current.user, @room) }
  end
end
