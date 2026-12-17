require "test_helper"

# A token lasts six hours: whoever loses the room, or the account, is taken out of the call by the server.
class Voice::RemovalTest < ActiveSupport::TestCase
  include VoiceTestHelper, ActiveJob::TestHelper

  setup do
    @room = rooms(:designers)
    @name = Voice.room_name(@room)
  end

  test "removing someone takes every participant of theirs out of the room, and nobody else" do
    with_voice_configured do
      stub_request(:post, %r{/ListParticipants}).to_return body: { participants: [
        { identity: "u#{users(:kevin).id}-a", name: "Kevin", metadata: { id: users(:kevin).id }.to_json, tracks: [] },
        { identity: "u#{users(:kevin).id}-b", name: "Kevin", metadata: { id: users(:kevin).id }.to_json, tracks: [] },
        { identity: "u#{users(:jason).id}-c", name: "Jason", metadata: { id: users(:jason).id }.to_json, tracks: [] } ] }.to_json
      removed = stub_request(:post, %r{/RemoveParticipant}).to_return body: "{}"

      Voice.remove_user(users(:kevin).id, room_id: @room.id)

      assert_requested removed, times: 2
      assert_requested(:post, %r{/RemoveParticipant}, times: 1) { JSON.parse(it.body)["identity"] == "u#{users(:kevin).id}-a" && JSON.parse(it.body)["room"] == @name }
      assert_not_requested(:post, %r{/RemoveParticipant}) { JSON.parse(it.body)["identity"].start_with?("u#{users(:jason).id}-") }
    end
  end

  test "without a room it looks through every call" do
    with_voice_configured do
      stub_request(:post, %r{/ListRooms}).to_return body: { rooms: [ { name: @name, num_participants: 1 } ] }.to_json
      stub_request(:post, %r{/ListParticipants}).to_return body: { participants: [
        { identity: "u#{users(:kevin).id}-a", name: "Kevin", metadata: { id: users(:kevin).id }.to_json, tracks: [] } ] }.to_json
      removed = stub_request(:post, %r{/RemoveParticipant}).to_return body: "{}"

      Voice.remove_user(users(:kevin).id)

      assert_requested removed, times: 1
    end
  end

  test "revoking a membership, banning and deactivating each queue the removal" do
    with_voice_configured do
      assert_enqueued_with job: Voice::RemoveUserJob, args: [ users(:kevin).id, @room.id ] do
        @room.memberships.revoke_from users(:kevin)
      end
      assert_enqueued_with(job: Voice::RemoveUserJob, args: [ users(:jason).id ]) { users(:jason).ban }
      assert_enqueued_with(job: Voice::RemoveUserJob, args: [ users(:david).id ]) { users(:david).deactivate }
    end
  end

  test "nothing is queued when voice isn't configured" do
    with_voice_unconfigured do
      assert_no_enqueued_jobs only: Voice::RemoveUserJob do
        @room.memberships.revoke_from users(:kevin)
        users(:jason).ban
      end
    end
  end

  test "the job asks LiveKit only when voice is configured" do
    with_voice_unconfigured do
      Voice.expects(:remove_user).never
      Voice::RemoveUserJob.perform_now(users(:kevin).id, @room.id)
    end
    with_voice_configured do
      Voice.expects(:remove_user).with(users(:kevin).id, room_id: @room.id)
      Voice::RemoveUserJob.perform_now(users(:kevin).id, @room.id)
    end
  end
end
