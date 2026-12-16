require "test_helper"

class Messages::ThreadsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
    @room = rooms(:designers)
    @parent = messages(:first)
  end

  test "show renders the parent and its replies" do
    reply = @room.messages.create!(body: "In the thread", parent: @parent, creator: users(:jason))

    get room_message_thread_url(@room, @parent)

    assert_response :success
    assert_select "turbo-frame#thread"
    assert_select "##{dom_id(reply, :thread)}"
  end

  test "a reply posted from the panel stays out of the room timeline" do
    assert_difference -> { @parent.reload.replies_count }, +1 do
      post room_messages_url(@room), params: { message: { plain_body: "Hi <b>there</b>", parent_id: @parent.id } }
    end
    assert_response :no_content

    reply = @parent.replies.last
    assert_equal "<p>Hi &lt;b&gt;there&lt;/b&gt;</p>", reply.body.body.to_html

    get room_messages_url(@room)
    assert_no_match "Hi &lt;b&gt;there", response.body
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
end
