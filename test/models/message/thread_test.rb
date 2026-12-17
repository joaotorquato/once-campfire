require "test_helper"

class Message::ThreadTest < ActiveSupport::TestCase
  setup do
    @room = rooms(:designers)
    @parent = messages(:first)
  end

  test "a reply to a message that no longer exists is invalid" do
    parent = @room.messages.create!(body: "soon gone", creator: users(:jason))
    parent.destroy

    reply = @room.messages.new(body: "too late", parent_id: parent.id, creator: users(:david))

    assert_not reply.valid?
    assert_includes reply.errors[:parent].join, "deleted"
  end

  test "a reply marks nobody unread" do
    assert_no_changes -> { memberships(:kevin_designers).reload.unread_at } do
      @room.messages.create!(body: "quiet", parent: @parent, creator: users(:david))
    end
  end

  test "a thread knows who is in it: the author of the message and everyone who replied" do
    @room.messages.create!(body: "one", parent: @parent, creator: users(:david))
    @room.messages.create!(body: "two", parent: @parent, creator: users(:kevin))
    @room.messages.create!(body: "three", parent: @parent, creator: users(:david))

    assert_equal [ users(:jason), users(:david), users(:kevin) ].map(&:id).sort, @parent.thread_participant_ids.sort
  end

  test "mentioning someone in a reply sends them a push" do
    assert_enqueued_jobs 1, only: Room::PushMessageJob do
      @room.messages.create!(body: "Hey #{mention_attachment_for(:kevin)}", parent: @parent, creator: users(:david))
    end
  end
end
