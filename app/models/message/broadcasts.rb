module Message::Broadcasts
  def broadcast_create(html: nil)
    return broadcast_reply_create(html: html) if reply?

    broadcast_append_to room, :messages, target: [ room, :messages ], **(html ? { html: html } : {})
    broadcast_unread_room_later
  end

  # A reply goes to its thread's panel and refreshes the chip under its message in the room.
  def broadcast_reply_create(html: nil)
    broadcast_append_to parent, :thread, target: [ parent, :thread_messages ], **(html ? { html: html } : {})
    parent.reload.broadcast_replace_to room, :messages, target: [ parent, :thread_chip ], partial: "messages/thread_chip", locals: { message: parent }
  end

  def broadcast_remove
    broadcast_remove_to(*broadcast_streamables)
  end

  # The thread panel of a message shows a copy of it: edits reach the panels that are open...
  def broadcast_thread_parent_replace
    broadcast_action_to self, :thread, action: :replace, target: [ self, :thread_parent ], partial: "messages/threads/message", locals: { message: self }
  end

  # ...and so does its deletion, which takes the replies with it.
  def broadcast_thread_parent_gone
    broadcast_action_to self, :thread, action: :update, target: "thread", partial: "messages/threads/gone"
  end

  # Where this message's changes are published: a reply lives in its thread, not in the room.
  def broadcast_streamables
    reply? ? [ parent, :thread ] : [ room, :messages ]
  end

  # Fanned out to the room's members rather than published on one global stream, so
  # that the timing of activity in a room only reaches people who are in it. Of those,
  # only the ones who still have it unread or are in it now: by the time this runs,
  # someone may have opened the room and moved on, and would see it marked unread again.
  def broadcast_unread_room
    payload = ActiveSupport::JSON.encode(roomId: room.id, at: created_at.to_f)

    room.memberships.unread.or(room.memberships.connected).pluck(:user_id).each do |user_id|
      ActionCable.server.broadcast UnreadRoomsChannel.stream_name_for(user_id), payload, coder: nil
    end
  end

  private
    # The fanout is one publish per member, which in a big room takes far longer than the
    # rest of posting a message, so it runs in a job rather than while the poster waits.
    def broadcast_unread_room_later
      Message::BroadcastUnreadRoomJob.perform_later(self)
    end
end
