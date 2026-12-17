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

  test "a reply marks nobody unread and pushes nothing" do
    assert_no_changes -> { memberships(:kevin_designers).reload.unread_at } do
      assert_no_enqueued_jobs only: Room::PushMessageJob do
        @room.messages.create!(body: "quiet", parent: @parent, creator: users(:david))
      end
    end
  end

  test "mentioning someone in a reply notifies them" do
    skip "Pending a product decision: should a mention inside a thread reply notify the person mentioned? Today it doesn't (no push, no unread)."

    assert_enqueued_jobs 1, only: Room::PushMessageJob do
      @room.messages.create!(body: "Hey #{mention_attachment_for(:kevin)}", parent: @parent, creator: users(:david))
    end
  end
end
