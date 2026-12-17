require "test_helper"

# What happens to a reply after it's posted: files, chip, boosts, edits, paging, a deleted parent and the panel's
# catch-up after a dropped connection. The basics of the panel are in threads_controller_test.rb.
class Messages::ThreadRepliesTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
    @room = rooms(:designers)
    @parent = messages(:first)
  end

  test "replying to a message that was deleted meanwhile is refused, not a server error" do
    parent = @room.messages.create!(body: "soon gone", creator: users(:jason))
    parent.destroy

    assert_no_difference -> { Message.count } do
      post room_messages_url(@room), params: { message: { body: "<p>too late</p>", parent_id: parent.id, client_message_id: "late" } }, as: :turbo_stream
    end
    assert_response :unprocessable_content
    assert_match "deleted", response.body
  end

  test "a file posted from the panel lands in the thread, not in the room" do
    post room_messages_url(@room), params: { message: {
      attachment: fixture_file_upload("moon.jpg", "image/jpeg"), parent_id: @parent.id, client_message_id: "file-in-thread" } }

    assert_response :success
    reply = Message.find_by!(client_message_id: "file-in-thread")
    assert_equal @parent, reply.parent
    assert reply.attachment.attached?
    assert_match dom_id(@parent, :thread_messages), response.body

    get room_messages_url(@room)
    assert_select "##{dom_id(reply)}", 0
  end

  test "the chip shows the new count after replying and after deleting a reply, with the fragment cache on" do
    with_memory_cache do
      get room_url(@room)
      assert_select "##{dom_id(@parent, :thread_chip)} .thread-chip", 0

      post room_messages_url(@room), params: { message: { body: "<p>one</p>", parent_id: @parent.id, client_message_id: "chip-1" } }, as: :turbo_stream
      get room_url(@room)
      assert_select "##{dom_id(@parent, :thread_chip)} .thread-chip", text: /1 reply/

      reply = Message.find_by!(client_message_id: "chip-1")
      post room_messages_url(@room), params: { message: { body: "<p>two</p>", parent_id: @parent.id, client_message_id: "chip-2" } }, as: :turbo_stream
      get room_url(@room)
      assert_select "##{dom_id(@parent, :thread_chip)} .thread-chip", text: /2 replies/

      delete room_message_url(@room, reply), as: :turbo_stream
      get room_url(@room)
      assert_select "##{dom_id(@parent, :thread_chip)} .thread-chip", text: /1 reply/
    end
  end

  test "posting and deleting a reply update the chip on the room stream" do
    assert_turbo_stream_broadcasts [ @room, :messages ], count: 1 do
      post room_messages_url(@room), params: { message: { body: "<p>hi</p>", parent_id: @parent.id, client_message_id: "live" } }, as: :turbo_stream
    end
    assert_rendered_turbo_stream_broadcast @room, :messages, action: "replace", target: [ @parent, :thread_chip ]

    reply = Message.find_by!(client_message_id: "live")
    ActionCable.server.pubsub.clear
    delete room_message_url(@room, reply), as: :turbo_stream
    assert_rendered_turbo_stream_broadcast @room, :messages, action: "replace", target: [ @parent, :thread_chip ]
    assert_rendered_turbo_stream_broadcast @parent, :thread, action: "remove", target: [ reply ]
  end

  test "boosting a reply goes to the thread stream only" do
    reply = @room.messages.create!(body: "boost me", parent: @parent, creator: users(:jason))

    assert_turbo_stream_broadcasts [ @parent, :thread ], count: 1 do
      assert_no_turbo_stream_broadcasts [ @room, :messages ] do
        post message_boosts_url(reply, format: :turbo_stream), params: { boost: { content: "🔥" } }
      end
    end
    assert_rendered_turbo_stream_broadcast @parent, :thread, action: "append", target: [ reply, :boosts ]
  end

  test "editing a reply goes to the thread stream only" do
    reply = @room.messages.create!(body: "old", parent: @parent, creator: users(:david))

    assert_turbo_stream_broadcasts [ @parent, :thread ], count: 2 do # the text and its "(edited)" tag
      assert_no_turbo_stream_broadcasts [ @room, :messages ] do
        patch room_message_url(@room, reply), params: { message: { body: "<p>new</p>" } }
      end
    end
    assert_rendered_turbo_stream_broadcast @parent, :thread, action: "replace", target: [ reply, :presentation ]
    assert_rendered_turbo_stream_broadcast @parent, :thread, action: "replace", target: [ reply, :edited ]
  end

  test "the panel pages back and forth through a thread longer than a page" do
    replies = create_replies(Message::Pagination::PAGE_SIZE + 5)

    get room_messages_url(@room, parent_id: @parent.id)
    assert_select ".message", Message::Pagination::PAGE_SIZE
    assert_select "##{dom_id(replies.first)}", 0
    assert_select "##{dom_id(replies.last)}"

    get room_messages_url(@room, parent_id: @parent.id, before: replies[5].id)
    assert_select ".message", 5
    assert_select "##{dom_id(replies.first)}"
    assert_select "##{dom_id(@parent)}", 0

    get room_messages_url(@room, parent_id: @parent.id, after: replies[4].id)
    assert_select ".message", Message::Pagination::PAGE_SIZE
    assert_select "##{dom_id(replies[5])}"
    assert_select "##{dom_id(replies[4])}", 0
  end

  test "the panel's catch-up brings replies missed, replies edited and replies deleted since" do
    seen = @room.messages.create!(body: "seen", parent: @parent, creator: users(:jason), created_at: 10.minutes.ago, updated_at: 10.minutes.ago)
    edited = @room.messages.create!(body: "before", parent: @parent, creator: users(:jason), created_at: 9.minutes.ago, updated_at: 9.minutes.ago)
    deleted = @room.messages.create!(body: "gone", parent: @parent, creator: users(:jason), created_at: 8.minutes.ago, updated_at: 8.minutes.ago)
    # Saving a body touches the message (its rich text does), so backdate once everything is created.
    [ seen, edited, deleted ].each { it.update_columns(updated_at: it.created_at) }
    since = 5.minutes.ago

    missed = @room.messages.create!(body: "missed", parent: @parent, creator: users(:jason))
    edited.update!(body: "after")
    deleted.destroy
    root = @room.messages.create!(body: "a room message", creator: users(:jason))

    get refresh_room_message_thread_url(@room, @parent), params: { since: since.to_fs(:epoch), shown: [ seen, edited, deleted ].map(&:id).join(",") }, as: :turbo_stream

    assert_response :success
    assert_select "turbo-stream[action=append][target=#{dom_id(@parent, :thread_messages)}] template ##{dom_id(missed)}"
    assert_select "turbo-stream[action=replace][target=#{dom_id(edited)}]"
    assert_select "turbo-stream[action=remove][target=#{dom_id(deleted)}]"
    assert_no_match dom_id(seen), response.body
    assert_no_match dom_id(root), response.body
  end

  test "the catch-up flags a thread that missed more than a page" do
    create_replies(Message::Pagination::PAGE_SIZE + 1)

    get refresh_room_message_thread_url(@room, @parent), params: { since: 1.day.ago.to_fs(:epoch) }, as: :turbo_stream

    assert_select "turbo-stream[action=append][incomplete]"
  end

  test "the catch-up of a thread from another room is not found" do
    assert_raises(ActiveRecord::RecordNotFound) do
      get refresh_room_message_thread_url(@room, messages(:fourth)), params: { since: 0 }, as: :turbo_stream
    end
  end

  private
    def create_replies(count)
      count.times.map do |index|
        @room.messages.create!(body: "reply #{index}", parent: @parent, creator: users(:jason), created_at: (count - index).minutes.ago)
      end
    end

    def with_memory_cache
      old_cache = Rails.cache
      old_collection_cache = ActionView::PartialRenderer.collection_cache
      old_controller_cache = ActionController::Base.cache_store
      old_caching = ActionController::Base.perform_caching

      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      ActionView::PartialRenderer.collection_cache = Rails.cache
      ActionController::Base.cache_store = Rails.cache
      ActionController::Base.perform_caching = true
      yield
    ensure
      Rails.cache = old_cache
      ActionView::PartialRenderer.collection_cache = old_collection_cache
      ActionController::Base.cache_store = old_controller_cache
      ActionController::Base.perform_caching = old_caching
    end
end
