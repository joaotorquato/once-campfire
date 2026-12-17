require "test_helper"

class Messages::ThreadsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
    @room = rooms(:designers)
    @parent = messages(:first)
  end

  test "show renders the parent, its replies as regular messages and a composer for the thread" do
    reply = @room.messages.create!(body: "In the thread", parent: @parent, creator: users(:jason))

    get room_message_thread_url(@room, @parent)

    assert_response :success
    assert_select "turbo-frame#thread"
    assert_select "##{dom_id(@parent, :thread_messages)} ##{dom_id(reply)}.message"
    assert_select "form##{dom_id(@parent, :thread_composer)} input[name='message[parent_id]'][value='#{@parent.id}']"
    assert_select "form##{dom_id(@parent, :thread_composer)} [data-composer-target='text']"
    assert_select "##{dom_id(@parent, :thread_area)}[data-messages-page-url-value*='parent_id=#{@parent.id}']"
  end

  test "a reply posted from the panel stays out of the room timeline" do
    assert_difference -> { @parent.reload.replies_count }, +1 do
      post room_messages_url(@room), params: { message: { body: "<p>Hi there</p>", parent_id: @parent.id, client_message_id: "c1" } }, as: :turbo_stream
    end
    assert_response :success
    assert_match dom_id(@parent, :thread_messages), response.body

    get room_messages_url(@room)
    assert_no_match "Hi there", response.body
  end

  test "the panel pages through the replies of its thread only" do
    reply = @room.messages.create!(body: "reply", parent: @parent, creator: users(:jason))

    get room_messages_url(@room, parent_id: @parent.id)
    assert_select "##{dom_id(reply)}"
    assert_select "##{dom_id(@parent)}", 0

    get room_messages_url(@room)
    assert_select "##{dom_id(reply)}", 0
  end

  test "replies can only target a root message of the same room" do
    other = messages(:fourth)
    reply = @room.messages.create!(body: "r", parent: @parent, creator: users(:david))

    assert_not @room.messages.new(body: "x", parent: other, creator: users(:david)).valid?
    assert_not @room.messages.new(body: "x", parent: reply, creator: users(:david)).valid?
  end

  test "chip lists who replied, newest first, and when" do
    @room.messages.create!(body: "a", parent: @parent, creator: users(:jason), created_at: 2.minutes.ago)
    @room.messages.create!(body: "b", parent: @parent, creator: users(:david), created_at: 1.minute.ago)
    @room.messages.create!(body: "c", parent: @parent, creator: users(:david))

    assert_equal [ users(:david), users(:jason) ], @parent.reload.reply_participants
    assert_in_delta Time.current, @parent.last_reply_at, 5

    get room_url(@room)
    assert_select "#message_#{@parent.id} .thread-chip .thread-chip__avatar", 2
    assert_select "#message_#{@parent.id} .thread-chip__last"
  end

  test "the author edits a reply" do
    reply = @room.messages.create!(body: "old", parent: @parent, creator: users(:david))

    patch room_message_url(@room, reply), params: { message: { body: "<p>new</p>" } }
    assert_equal "<p>new</p>", reply.reload.body.body.to_html
  end

  test "deleting a reply updates the thread count" do
    reply = @room.messages.create!(body: "bye", parent: @parent, creator: users(:david))

    assert_difference -> { @parent.reload.replies_count }, -1 do
      delete room_message_url(@room, reply), as: :turbo_stream
    end
    assert_not Message.exists?(reply.id)
  end

  test "only the author or an administrator can change a reply" do
    reply = @room.messages.create!(body: "mine", parent: @parent, creator: users(:jason))
    sign_in :kevin

    patch room_message_url(@room, reply), params: { message: { body: "hacked" } }
    assert_response :forbidden
    delete room_message_url(@room, reply)
    assert_response :forbidden
  end

  test "a link to a reply opens the room at its message with the thread panel" do
    reply = @room.messages.create!(body: "find me", parent: @parent, creator: users(:jason))

    get room_at_message_url(@room, reply)

    assert_response :success
    assert_select "turbo-frame#thread[src='#{room_message_thread_path(@room, @parent)}']"
  end

  test "search finds replies and links to them" do
    reply = @room.messages.create!(body: "a needleword in a thread", parent: @parent, creator: users(:jason))

    get searches_url(q: "needleword")

    assert_response :success
    assert_select "##{dom_id(reply)}"
    assert_select "##{dom_id(reply)} a[href='#{room_at_message_path(@room, reply)}']"
  end

  test "a reply is not pushed and does not mark the room unread, a message in the timeline does" do
    memberships(:kevin_designers).update!(unread_at: nil)

    assert_no_enqueued_jobs only: Room::PushMessageJob do
      @room.messages.create!(body: "quiet", parent: @parent, creator: users(:jason))
    end
    assert_nil memberships(:kevin_designers).reload.unread_at

    assert_enqueued_jobs 1, only: Room::PushMessageJob do
      @room.messages.create!(body: "loud", creator: users(:jason))
    end
    assert memberships(:kevin_designers).reload.unread_at
  end

  test "replying refreshes the thread chip in the room with the new count" do
    post room_messages_url(@room), params: { message: { body: "<p>One more</p>", parent_id: @parent.id, client_message_id: "c2" } }, as: :turbo_stream

    assert_rendered_turbo_stream_broadcast @room, :messages, action: "replace", target: [ @parent, :thread_chip ] do
      assert_select ".thread-chip", text: /1 reply/
    end
  end

  test "deleting the original message deletes its replies" do
    reply = @room.messages.create!(body: "orphan?", parent: @parent, creator: users(:jason))

    @parent.destroy

    assert_not Message.exists?(reply.id)
  end

  test "the panel of a message from another room, or of a room you are not in, is not found" do
    other = messages(:fourth)
    assert_not_equal @room.id, other.room_id

    assert_raises(ActiveRecord::RecordNotFound) { get room_message_thread_url(@room, other) }
    assert_raises(ActiveRecord::RecordNotFound) { get room_message_thread_url(other.room, other) } if other.room.memberships.where(user: users(:david)).none?
  end

  test "a reply cannot be the root of a thread of its own" do
    reply = @room.messages.create!(body: "reply", parent: @parent, creator: users(:jason))

    assert_raises(ActiveRecord::RecordNotFound) { get room_message_thread_url(@room, reply) }
  end
end
