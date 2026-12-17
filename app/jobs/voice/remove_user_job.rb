# Takes someone out of a room's call (or of every call) after they lost the room or their account.
class Voice::RemoveUserJob < ApplicationJob
  def perform(user_id, room_id = nil)
    Voice.remove_user(user_id, room_id: room_id) if Voice.enabled?
  end
end
