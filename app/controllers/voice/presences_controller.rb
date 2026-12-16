# Initial "who is in voice" snapshot for the sidebar. Kept out of the sidebar itself because
# that response is cached; live changes then arrive through the per-room :voice streams.
class Voice::PresencesController < ApplicationController
  def show
    @rooms = Current.user.rooms.reject(&:direct?)
    @presence = Voice::Presence.for_rooms(@rooms)
  end
end
