require "application_system_test_case"

# "(edited)" beside the time of a message whose text was edited, live and in every place a message is shown.
class EditedTagTest < ApplicationSystemTestCase
  setup do
    @room = rooms(:designers)
    @mine = messages(:third) # jz's
    @reply = @room.messages.create!(body: "A reply of mine", parent: @mine, creator: users(:jz))
    sign_in "jz@37signals.com"
  end

  test "an unedited message has no tag, an edited one gets it at once with a hover title, and a reload keeps it" do
    join_room @room
    assert_no_selector "##{dom_id(@mine)} .message__edited", text: "edited"

    edit_in_room @mine, "Changed text"

    assert_selector "##{dom_id(@mine)} .message__edited", text: "(edited)"
    assert_match(/\AEdited /, find("##{dom_id(@mine)} .message__edited")[:title])
    visit room_url(@room)
    assert_selector "##{dom_id(@mine)} .message__edited", text: "(edited)"
    assert_no_selector "##{dom_id(messages(:second))} .message__edited", text: "edited"
  end

  test "saving without changing the text does not mark it edited" do
    join_room @room
    within_message(@mine) do
      reveal_message_actions
      find(".message__edit-btn").click
      click_on "Save changes"
    end

    assert_selector "##{dom_id(@mine)} .message__body"
    assert_no_selector "##{dom_id(@mine)} .message__edited", text: "edited"
  end

  test "someone else with the room open sees it appear live" do
    join_room @room
    using_session("David") do
      sign_in "david@37signals.com"
      join_room @room
      assert_no_selector "##{dom_id(@mine)} .message__edited", text: "edited"
    end

    edit_in_room @mine, "Changed for all"

    using_session("David") do
      assert_selector "##{dom_id(@mine)} .message__edited", text: "(edited)"
    end
  end

  test "in the thread panel: an edited reply and the copy of an edited parent" do
    @reply.update!(body: "Reply changed", edited_at: Time.current)
    @mine.update!(body: "Parent changed", edited_at: Time.current)
    join_room @room
    within_message(@mine) { find(".message__thread-btn", visible: :all).click }

    assert_selector "aside.thread ##{dom_id(@reply)} .message__edited", text: "(edited)"
    assert_selector "aside.thread .thread__parent .message__edited", text: "(edited)"
  end

  test "in search results" do
    found = @room.messages.create!(body: "Needle in a haystack", creator: users(:jz), edited_at: Time.current)
    visit searches_url(q: "haystack")

    assert_selector "#search-results ##{dom_id(found)} .message__edited", text: "(edited)"
  end

  private
    def edit_in_room(message, text)
      within_message(message) do
        reveal_message_actions
        find(".message__edit-btn").click
        fill_in_rich_text_area "message_body", with: text
        click_on "Save changes"
      end
    end
end
