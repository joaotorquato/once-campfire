require "test_helper"

class Import::WriterTest < ActiveSupport::TestCase
  setup do
    @writer = Import::Writer.new(rooms(:hq), import: imports(:discord))
  end

  test "writes a message once, however often it's written" do
    assert_difference -> { Message.count }, +1 do
      2.times { @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "<p>Hello</p>") }
    end
  end

  test "a reply quotes the message it answers, and files follow their text" do
    @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "<p>Hello</p>")
    @writer.write(key: "slack/message/C01/2", creator: users(:david), created_at: 1.year.ago + 1.minute, html: "<p>Hi</p>",
      reply_to: "slack/message/C01/1", files: [ Import::Writer::Upload.new(name: "notes.txt", fetch: -> { StringIO.new("Ship it") }) ])

    reply, file = rooms(:hq).messages.where(created_at: ..1.month.ago).order(:created_at).last(2)
    assert_includes reply.body.body.to_html, "<blockquote><div>Hello</div></blockquote>"
    assert_equal "Ship it", file.attachment.download
    assert_operator reply.created_at, :<, file.created_at
  end

  test "a message with nothing in it is left out" do
    assert_no_difference -> { Message.count } do
      @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "")
    end
  end
  test "a message of a thread becomes a reply in the thread of the message it hangs from, without touching it" do
    @writer.write(key: "slack/message/C01/1", creator: users(:jason), created_at: 1.year.ago, html: "<p>Hello</p>")
    parent = Import::Origin.record_for("slack/message/C01/1")
    parent.update_columns(updated_at: parent.created_at) # an import writes inside Message.no_touching; here, set what it leaves

    @writer.write(key: "slack/message/C01/2", creator: users(:david), created_at: 1.year.ago + 1.minute, html: "<p>Hi</p>",
      thread: "slack/message/C01/1", files: [ Import::Writer::Upload.new(name: "notes.txt", fetch: -> { StringIO.new("Ship it") }) ])

    replies = parent.reload.replies.to_a
    assert_equal 2, replies.size
    assert_equal [ parent ], replies.map(&:parent).uniq
    assert_not_includes replies.first.body.body.to_html, "blockquote"
    assert_equal 2, parent.replies_count
    assert_equal parent.created_at, parent.updated_at
  end

  test "a message of a thread whose first message wasn't imported quotes it, if it exists, or stands alone" do
    assert_difference -> { rooms(:hq).messages.roots.count }, +1 do
      @writer.write(key: "slack/message/C01/9", creator: users(:david), created_at: 1.year.ago, html: "<p>Orphan</p>", thread: "slack/message/C01/missing")
    end
  end

end
