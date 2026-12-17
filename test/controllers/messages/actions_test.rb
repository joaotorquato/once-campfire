require "test_helper"

class Messages::ActionsTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
    @room = rooms(:designers)
    @message = messages(:first)
  end

  test "a text message has Reply first, then Reply in thread, then the options menu" do
    get room_url(@room)

    row = css_select("#message_#{@message.id} .message__actions > *")
    assert_equal %w[ message__reply-btn message__thread-btn ], row.first(2).map { it["class"].split.grep(/message__(reply|thread)-btn/).first }
    assert_equal "details", row.last.name
    assert_select "#message_#{@message.id} .message__reply-btn[data-action='reply#reply'][type=button]"
    assert_select "#message_#{@message.id} .message__reply-btn .for-screen-reader", text: "Reply"
  end

  test "a message with a file has no Reply button in the row, since there is no text to quote" do
    post room_messages_url(@room, format: :turbo_stream), params: { message: { attachment: fixture_file_upload("moon.jpg", "image/jpeg"), client_message_id: 998 } }
    file_message = Message.last

    get room_url(@room)

    assert_select "#message_#{file_message.id} .message__thread-btn", 1
    assert_select "#message_#{file_message.id} .message__reply-btn", 0
  end

  test "a reply in the thread panel has Reply but not Reply in thread, threads are one level deep" do
    reply = @room.messages.create!(body: "In the thread", parent: @message, creator: users(:jason))

    get room_message_thread_url(@room, @message)

    assert_select "#message_#{reply.id} .message__reply-btn[data-action='reply#reply']", 1
    assert_select "#message_#{reply.id} .message__thread-btn", 0
  end
end
