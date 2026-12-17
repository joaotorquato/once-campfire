require "application_system_test_case"

# The thread panel and its chip beyond the basics: following its message, the address bar, who is told about replies,
# search, and what an accessibility tool is told. (Basics: threads_test.rb.)
class ThreadSurfacesTest < ApplicationSystemTestCase
  setup do
    @room = rooms(:designers)
    @parent = messages(:third) # JZ's
    sign_in "jz@37signals.com"
  end

  test "a panel that is open follows the message: edits show in its copy, and deleting it says so" do
    using_session("Kevin") do
      sign_in "kevin@37signals.com"
      join_room @room
      open_thread @parent
      assert_selector "aside.thread .thread__parent", text: "Third time's a charm."
    end

    join_room @room
    within_message(@parent) do
      reveal_message_actions
      find(".message__edit-btn").click
      fill_in_rich_text_area "message_body", with: "Edited while you watch"
      click_on "Save changes"
    end

    using_session("Kevin") do
      assert_selector "aside.thread .thread__parent", text: "Edited while you watch"
    end

    within_message(@parent) do
      reveal_message_actions
      find(".message__edit-btn").click
      accept_confirm { click_on "Delete message" }
    end

    using_session("Kevin") do
      assert_selector "aside.thread .thread__gone[role=alert]", text: "was deleted"
      assert_no_selector "aside.thread lexxy-editor"
      find("aside.thread .thread__close").click
      assert_no_selector "aside.thread"
    end
  end

  test "a reply sent from a panel whose message was deleted without it hearing fails instead of vanishing" do
    join_room @room
    open_thread @parent
    Message.where(id: @parent.id).delete_all # gone, and nobody told the panel (its connection was down, say)

    thread_editor.click
    thread_editor.send_keys "Anybody there?", :enter

    assert_selector "aside.thread .message--failed .message__body", text: "Anybody there?"
  end

  test "the open thread is in the address: it survives a reload, Back closes it, and the link opens it for someone else" do
    join_room @room
    open_thread @parent
    assert_includes page.current_url, "thread=#{@parent.id}"

    page.refresh
    assert_selector "aside.thread .thread__parent", text: "Third time's a charm."

    page.go_back
    assert_no_selector "aside.thread"
    assert_not_includes page.current_url, "thread="

    visit room_url(@room, thread: @parent.id)
    assert_selector "aside.thread .thread__parent", text: "Third time's a charm."

    find("aside.thread .thread__close").click
    assert_no_selector "aside.thread"
    assert_not_includes page.current_url, "thread="
  end

  test "a participant sees which threads have replies from others they haven't opened, and opening one clears it" do
    @room.messages.create!(body: "A reply from Kevin", parent: @parent, creator: users(:kevin))
    join_room @room
    execute_script "localStorage.setItem('thread-seen-baseline', '1')" # a browser that has been using chips for a while
    join_room @room

    assert_selector "##{dom_id(@parent, :thread_chip)} .thread-chip--new .thread-chip__new", text: "New"

    open_thread @parent
    assert_no_selector "##{dom_id(@parent, :thread_chip)} .thread-chip--new"

    join_room @room
    assert_no_selector ".thread-chip--new"
  end

  test "your own reply isn't news to you, and neither is a thread you aren't in" do
    @room.messages.create!(body: "Mine", parent: @parent, creator: users(:jz))
    other = messages(:second) # David's, with a reply from Kevin: JZ isn't in that thread
    @room.messages.create!(body: "Not for JZ", parent: other, creator: users(:kevin))
    join_room @room
    execute_script "localStorage.setItem('thread-seen-baseline', '1')"
    join_room @room

    assert_selector "##{dom_id(@parent, :thread_chip)} .thread-chip"
    assert_selector "##{dom_id(other, :thread_chip)} .thread-chip"
    assert_no_selector ".thread-chip--new"
  end

  test "from a search result, the chip of a message with a thread opens its room with the panel" do
    root = @room.messages.create!(body: "needleword at the start", creator: users(:jz))
    @room.messages.create!(body: "needleword in the thread", parent: root, creator: users(:kevin))

    visit searches_url(q: "needleword")
    assert_selector ".message__reply-context", text: "Reply in the thread of JZ"
    find("##{dom_id(root, :thread_chip)} .thread-chip").click

    assert_current_path %r{\A/rooms/#{@room.id}\?thread=#{root.id}}
    assert_selector "aside.thread .thread__messages", text: "needleword in the thread"
  end

  test "the panel's resize handle tells assistive technology where it is" do
    join_room @room
    open_thread @parent

    assert_equal "separator", find(".thread__resize")["role"]
    assert_in_delta panel_width, find(".thread__resize")["aria-valuenow"].to_f, 2
    assert find(".thread__resize")["aria-valuemin"].to_i < find(".thread__resize")["aria-valuemax"].to_i

    before = find(".thread__resize")["aria-valuenow"].to_i
    find(".thread__resize").send_keys :left
    page.document.synchronize do
      raise Capybara::ExpectationNotMet, "aria-valuenow didn't follow" unless find(".thread__resize")["aria-valuenow"].to_i == before + 32
    end
  end

  test "deleting the message in the middle gives the time back to the one that followed it in the same minute" do
    base = Time.current.beginning_of_minute - 10.minutes
    first = @room.messages.create!(body: "Minute one", creator: users(:david), created_at: base + 5.seconds)
    middle = @room.messages.create!(body: "Minute two", creator: users(:david), created_at: base + 70.seconds)
    last = @room.messages.create!(body: "Still minute two", creator: users(:david), created_at: base + 90.seconds)

    join_room @room
    assert_selector "##{dom_id(last)}.message--same-minute", visible: :all

    middle.destroy
    middle.broadcast_remove

    assert_no_selector "##{dom_id(middle)}"
    assert_no_selector "##{dom_id(last)}.message--same-minute", visible: :all
    within_message(last) { assert_selector ".message__permalink" }
    within_message(first) { assert_selector ".message__permalink" }
  end

  private
    def open_thread(message)
      within_message(message) { find(".message__thread-btn", visible: :all).click }
      assert_selector "aside.thread .thread__composer"
      assert_selector "aside.thread turbo-cable-stream-source[connected]", visible: :all
    end

    def thread_editor = find("aside.thread .thread__composer lexxy-editor .lexxy-editor__content")

    def panel_width = evaluate_script("document.querySelector('aside.thread').getBoundingClientRect().width")
end
