require "test_helper"

# Where a thread shows up besides its panel: direct rooms, search, the room's URL, what an open panel is told about its
# message, and the API bots use.
class Messages::ThreadSurfacesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    sign_in :david
    @room = rooms(:designers)
    @parent = messages(:first)
  end

  test "a thread works in a direct room, and stays between its two people" do
    direct = rooms(:david_and_kevin)
    parent = direct.messages.create!(body: "Between us", creator: users(:kevin))

    get room_message_thread_url(direct, parent)
    assert_response :success
    assert_select "aside.thread"

    assert_difference -> { parent.replies.count }, +1 do
      post room_messages_url(direct), params: { message: { body: "<p>Yes</p>", parent_id: parent.id, client_message_id: "dm1" } }, as: :turbo_stream
    end
    assert_response :success
    assert_no_match "Yes", direct.messages.roots.map(&:plain_text_body).join

    sign_in :jason
    assert_raises(ActiveRecord::RecordNotFound) { get room_message_thread_url(direct, parent) }
  end

  test "a room's URL with ?thread= opens that thread's panel, and ignores one that isn't a message of the room" do
    get room_url(@room, thread: @parent.id)
    assert_select "turbo-frame#thread[src='#{room_message_thread_path(@room, @parent)}']"

    get room_url(@room, thread: messages(:fourth).id) # another room's
    assert_select "turbo-frame#thread:not([src])"

    reply = @room.messages.create!(body: "reply", parent: @parent, creator: users(:jason))
    get room_url(@room, thread: reply.id) # a reply has no thread of its own
    assert_select "turbo-frame#thread:not([src])"

    get room_url(@room, thread: "nope")
    assert_response :success
    assert_select "turbo-frame#thread:not([src])"
  end

  test "search shows where a reply comes from, and the chip of a message with a thread opens the room with it" do
    root = @room.messages.create!(body: "chipword at the start", creator: users(:jason))
    reply = @room.messages.create!(body: "chipword inside", parent: root, creator: users(:kevin))

    get searches_url(q: "chipword")

    assert_response :success
    assert_select "##{dom_id(root)} .thread-chip[data-thread-chip-room-url-value='#{room_path(@room, thread: root.id)}']"
    assert_select "##{dom_id(reply)} a.message__reply-context[href='#{room_at_message_path(@room, reply)}']", text: /Reply in the thread of Jason/
    assert_select "##{dom_id(root)} a.message__reply-context", 0
  end

  test "the chip tells the script who is in the thread and who replied last" do
    @room.messages.create!(body: "one", parent: @parent, creator: users(:david))
    last = @room.messages.create!(body: "two", parent: @parent, creator: users(:kevin))

    get room_url(@room)

    chip = css_select("##{dom_id(@parent, :thread_chip)} .thread-chip").first
    assert_equal [ users(:jason), users(:david), users(:kevin) ].map(&:id).sort, JSON.parse(chip["data-thread-chip-participants-value"]).sort
    assert_equal last.creator_id.to_s, chip["data-thread-chip-last-replier-value"]
    assert_equal last.created_at.to_fs(:epoch), chip["data-thread-chip-last-reply-at-value"]
  end

  test "editing the message tells the panels that have its thread open" do
    @parent.update!(creator: users(:david))

    assert_turbo_stream_broadcasts [ @parent, :thread ], count: 1 do
      patch room_message_url(@room, @parent), params: { message: { body: "<p>edited</p>" } }
    end
    assert_rendered_turbo_stream_broadcast @parent, :thread, action: "replace", target: [ @parent, :thread_parent ]
  end

  test "deleting the message tells the panels that have its thread open, and a reply being deleted does not" do
    mine = @room.messages.create!(body: "mine", creator: users(:david))
    reply = @room.messages.create!(body: "reply", parent: mine, creator: users(:david))

    sent = capture_turbo_stream_broadcasts([ mine, :thread ]) { delete room_message_url(@room, reply, format: :turbo_stream) }
    assert_equal %w[ remove ], sent.map { it["action"] }

    sent = capture_turbo_stream_broadcasts([ mine, :thread ]) { delete room_message_url(@room, mine, format: :turbo_stream) }
    assert_equal [ [ "update", "thread" ] ], sent.map { [ it["action"], it["target"] ] }
  end

  test "the panel's notice for a deleted message has a way to close it" do
    html = ApplicationController.render(partial: "messages/threads/gone")

    assert_includes html, "was deleted"
    assert_includes html, "thread#close"
  end

  # The API bots use

  test "a bot reads the replies of a thread, and the room's count and next page leave replies out" do
    reset! # the bot isn't signed in as David
    watercooler = rooms(:watercooler)
    roots = Message::PAGE_SIZE.times.map { |i| watercooler.messages.create!(body: "root #{i}", creator: users(:david), created_at: (100 - i).minutes.ago) }
    newest_replies = 3.times.map { |i| watercooler.messages.create!(body: "reply #{i}", parent: roots.last, creator: users(:jason)) }
    bot = users(:bender)

    get room_bot_api_messages_url(watercooler), headers: { "Authorization" => "Bearer #{bot.bot_key}" }

    assert_response :success
    assert_equal watercooler.messages.roots.count.to_s, response.headers["X-Total-Count"]
    assert_equal Message::PAGE_SIZE, JSON.parse(response.body).size
    assert_empty JSON.parse(response.body).map { it["id"] } & newest_replies.map(&:id)

    get room_bot_api_messages_url(watercooler, parent_id: roots.last.id), headers: { "Authorization" => "Bearer #{bot.bot_key}" }
    assert_equal newest_replies.map(&:id), JSON.parse(response.body).map { it["id"] }
    assert_equal "3", response.headers["X-Total-Count"]
    assert_nil response.headers["Link"]
  end

  test "next page is not offered when only replies come after the page" do
    reset!
    watercooler = rooms(:watercooler)
    watercooler.messages.where(parent_id: nil).find_each { |m| m.update_columns(created_at: 2.days.ago) }
    root = watercooler.messages.create!(body: "last root", creator: users(:david), created_at: 1.day.ago)
    watercooler.messages.create!(body: "reply after it", parent: root, creator: users(:jason), created_at: 1.hour.ago)

    get room_bot_api_messages_url(watercooler, after: watercooler.messages.roots.order(:created_at).first.id),
      headers: { "Authorization" => "Bearer #{users(:bender).bot_key}" }

    assert_response :success
    assert_nil response.headers["Link"]
  end

  test "a bot posts a reply into a thread with parent_id, and gets 201 like for any message" do
    reset!
    watercooler = rooms(:watercooler)
    root = watercooler.messages.create!(body: "question", creator: users(:david))

    assert_difference -> { root.replies.count }, +1 do
      assert_no_difference -> { watercooler.messages.roots.count } do
        post room_bot_api_messages_url(watercooler, parent_id: root.id), params: +"an answer", headers: { "Authorization" => "Bearer #{users(:bender).bot_key}" }
      end
    end

    assert_response :created
    assert_equal users(:bender), root.replies.last.creator
  end

  test "mentioning a bot in a reply sends it a webhook that says which thread the reply is in" do
    watercooler = rooms(:watercooler)
    root = watercooler.messages.create!(body: "question", creator: users(:david))

    assert_enqueued_with job: Bot::WebhookJob do
      post room_messages_url(watercooler), params: { message: { body: "<div>Hey #{mention_attachment_for(:bender)}</div>", parent_id: root.id, client_message_id: "bot-reply" } }, as: :turbo_stream
    end
    assert_response :success
    assert_equal root, Message.find_by!(client_message_id: "bot-reply").parent
  end
end
