# Authorizes the room message stream when the subscription is made, so that revoking a
# membership actually stops delivery.
#
# Turbo's stock channel verifies only the signature on the stream name. That name carries
# no expiry and no binding to a user, so one harvested while a member keeps working after
# the membership is gone. Reconnecting makes it worse rather than better: revoking a
# membership disconnects the user with reconnect: true, and the client then replays its
# subscriptions on the fresh socket.
#
# The room is derived from the verified stream name rather than taken as a parameter, so
# there's nothing for a subscriber to point somewhere else. The subscriber also doesn't
# get to choose the channel: Turbo::StreamsChannel turns these stream names away, so this
# is the only way onto them. See lib/rails_ext/room_streams_are_authorized.rb.
class RoomMessagesChannel < ApplicationCable::Channel
  extend  Turbo::Streams::StreamName
  include Turbo::Streams::StreamName::ClassMethods

  # The streams of a room that only its members may follow: its messages, a thread of one of its messages
  # (named by the message) and who is in its voice call.
  STREAM_SUFFIXES = %w[ messages thread voice ].freeze

  class << self
    # True for the stream names this channel exists to guard, whoever is asking.
    def guarded_stream?(stream_name)
      STREAM_SUFFIXES.include?(stream_name.to_s.split(":", 2).second)
    end

    def subscribable_room(user, stream_name)
      gid_param, suffix = stream_name.to_s.split(":", 2)

      if STREAM_SUFFIXES.include?(suffix) && room_id = room_id_from(gid_param, suffix)
        user.rooms.find_by(id: room_id)
      end
    end

    private
      # Messages and voice are the room's own; a thread belongs to the room of the message it hangs from.
      def room_id_from(gid_param, suffix)
        record = GlobalID::Locator.locate gid_param, only: (suffix == "thread" ? Message : Room)
        suffix == "thread" ? record.room_id : record.id
      rescue ActiveRecord::RecordNotFound
        nil
      end
  end

  def subscribed
    if stream_name = authorized_stream_name
      stream_from stream_name
    else
      reject
    end
  end

  private
    def authorized_stream_name
      stream_name = verified_stream_name_from_params
      stream_name if stream_name.present? && self.class.subscribable_room(current_user, stream_name)
    end
end
