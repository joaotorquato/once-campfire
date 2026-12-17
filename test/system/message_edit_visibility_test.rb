require "application_system_test_case"

# The server lets only the author or an administrator edit (and so delete) a message; the Edit button follows the same rule.
class MessageEditVisibilityTest < ApplicationSystemTestCase
  setup do
    @room = rooms(:designers)
    @mine = messages(:third)    # jz's
    @theirs = messages(:second) # david's
    @their_reply = @room.messages.create!(body: "Their reply", parent: @mine, creator: users(:kevin))
    @my_reply = @room.messages.create!(body: "My reply", parent: @mine, creator: users(:jz))
  end

  test "a member sees Edit on their own messages only, in the room and in the thread panel" do
    sign_in "jz@37signals.com"
    join_room @room

    assert_edit_visible @mine
    assert_no_edit_visible @theirs

    within_message(@mine) { find(".message__thread-btn", visible: :all).click }
    assert_selector "aside.thread ##{dom_id(@their_reply)}"
    assert_edit_visible @my_reply
    assert_no_edit_visible @their_reply
  end

  test "an administrator sees Edit on everyone's messages" do
    sign_in "david@37signals.com"
    join_room @room

    assert_edit_visible @theirs
    assert_edit_visible @mine
  end

  private
    def assert_edit_visible(message) = assert edit_button_shown?(message), "expected Edit on #{message.body.to_plain_text}"
    def assert_no_edit_visible(message) = assert_not edit_button_shown?(message), "expected no Edit on #{message.body.to_plain_text}"

    def edit_button_shown?(message)
      execute_script "document.getElementById('#{dom_id(message)}').querySelector('.message__options-btn').click()"
      page.document.synchronize { raise Capybara::ExpectationNotMet unless evaluate_script("!!document.getElementById('#{dom_id(message)}').querySelector('.message__edit-btn')") }
      shown = evaluate_script("document.getElementById('#{dom_id(message)}').querySelector('.message__edit-btn').offsetWidth > 0")
      execute_script "document.getElementById('#{dom_id(message)}').querySelector('details').open = false"
      shown
    end
end
