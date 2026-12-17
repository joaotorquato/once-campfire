require "application_system_test_case"

class ThreadsTest < ApplicationSystemTestCase
  setup do
    @room = rooms(:designers)
    @parent = messages(:third)

    sign_in "jz@37signals.com"
    join_room @room
  end

  test "opening a thread takes the keyboard there, Esc closes it and gives it back to the room" do
    open_thread @parent

    assert_focus_within "aside.thread"
    thread_editor.send_keys "typed straight away"
    assert_selector "aside.thread lexxy-editor", text: "typed straight away"

    find("aside.thread lexxy-editor .lexxy-editor__content").send_keys :escape

    assert_no_selector "aside.thread"
    assert_focus_within "#composer"
  end

  test "replies that arrive while the connection is down show in the open panel once it's back" do
    open_thread @parent
    reply_in_thread "Before the drop"

    drop_connection
    @room.messages.create!(body: "Missed while away", parent: @parent, creator: users(:kevin))
    assert_no_selector "aside.thread .message__body", text: "Missed while away"

    restore_connection

    within("aside.thread") { assert_selector ".message__body", text: "Missed while away", wait: 10 }
    within("aside.thread") { assert_selector ".message__body", text: "Before the drop", count: 1 }
    assert_no_selector "##{dom_id(@room, :messages)} .message__body", text: "Missed while away"
  end

  test "a reply shows live in someone else's open panel and on their chip, and stays out of their timeline" do
    using_session("Kevin") do
      sign_in "kevin@37signals.com"
      join_room @room
      open_thread @parent
    end

    open_thread @parent
    reply_in_thread "Hello from the thread"

    using_session("Kevin") do
      within("aside.thread") { assert_selector ".message__body", text: "Hello from the thread" }
      assert_selector "##{dom_id(@parent, :thread_chip)} .thread-chip", text: "1 reply"
      assert_no_selector "##{dom_id(@room, :messages)} .message__body", text: "Hello from the thread"
    end
  end

  test "Reply quotes into the composer of the place it's clicked in, and a message with a file has no quick Reply" do
    with_file = @room.messages.create!(creator: users(:kevin), attachment: { io: file_fixture("moon.jpg").open, filename: "moon.jpg" })
    reply = @room.messages.create!(body: "Quote this reply", parent: @parent, creator: users(:kevin))
    join_room @room

    within_message(@parent) { reveal_and_click ".message__reply-btn" }
    assert_selector "#composer lexxy-editor blockquote", text: @parent.plain_text_body

    within_message(with_file) do
      find(".message__body-content").hover
      assert_no_selector ".message__reply-btn", visible: :all
    end

    open_thread @parent
    within("aside.thread ##{dom_id(reply)}") { reveal_and_click ".message__reply-btn" }
    assert_selector "aside.thread lexxy-editor blockquote", text: "Quote this reply"
    assert_no_selector "#composer lexxy-editor blockquote", text: "Quote this reply"
  end

  test "Up edits your last reply, Esc closes the edit before the panel, and the same thread opens again" do
    open_thread @parent
    reply_in_thread "My reply"

    thread_editor.send_keys :up
    assert_selector "aside.thread .message__body-content--editing lexxy-editor", text: "My reply"
    assert_no_selector "##{dom_id(@room, :messages)} .message__body-content--editing"

    find("aside.thread .message__body-content--editing lexxy-editor .lexxy-editor__content").send_keys :escape
    assert_no_selector "aside.thread .message__body-content--editing"
    assert_selector "aside.thread"

    thread_editor.send_keys :escape
    assert_no_selector "aside.thread"

    open_thread @parent
    within("aside.thread") { assert_selector ".message__body", text: "My reply" }
  end

  test "a file attached in the panel goes to the thread" do
    open_thread @parent

    within("aside.thread") do
      find("input[type=file][data-action~='composer#filePicked']", visible: :all).set(file_fixture("moon.jpg").to_s)
      assert_selector ".composer__file", text: "moon"
      click_on "send"
      assert_selector ".message[data-message-id]:not([data-pending-message]) .message__attachment, .message[data-message-id]:not([data-pending-message]) img", wait: 10
    end

    reply = @parent.replies.last
    assert reply.attachment.attached?
    assert_no_selector "##{dom_id(@room, :messages)} ##{dom_id(reply)}"
  end

  test "each thread keeps its own draft, apart from the room's" do
    other = messages(:second)

    open_thread @parent
    thread_editor.send_keys "Draft for the third message"
    close_thread

    open_thread other
    assert_no_selector "aside.thread lexxy-editor", text: "Draft for the third message"
    close_thread
    assert_no_selector "#composer lexxy-editor", text: "Draft for the third message"

    open_thread @parent
    assert_selector "aside.thread lexxy-editor", text: "Draft for the third message"
  end

  test "the panel's edge resizes with the keyboard, double-click resets it, and the width is kept" do
    open_thread @parent
    width = panel_width

    find(".thread__resize").send_keys :arrow_left, :arrow_left
    assert_in_delta width + 64, panel_width, 2
    assert_equal (width + 64).round.to_s, evaluate_script("localStorage.getItem('thread-width')")

    close_thread
    open_thread @parent
    assert_in_delta width + 64, panel_width, 2

    find(".thread__resize").double_click
    assert_in_delta width, panel_width, 2
    assert_nil evaluate_script("localStorage.getItem('thread-width')")
  end

  test "on a narrow screen the panel takes the whole width" do
    page.driver.browser.manage.window.resize_to(500, 900)
    join_room @room
    open_thread @parent

    assert_in_delta evaluate_script("document.documentElement.clientWidth"), panel_width, 2
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1400)
  end

  private
    def open_thread(message)
      within_message(message) { reveal_and_click ".message__thread-btn" }
      assert_selector "aside.thread"
      assert_selector "aside.thread turbo-cable-stream-source[connected]", visible: :all
    end

    def close_thread
      within("aside.thread") { click_on "Close thread" }
      assert_no_selector "aside.thread"
    end

    def reveal_and_click(selector)
      find(".message__body-content").hover
      find(selector).click
    end

    def thread_editor
      find("aside.thread lexxy-editor .lexxy-editor__content")
    end

    def reply_in_thread(text)
      thread_editor.click
      thread_editor.send_keys text, :enter
      within("aside.thread") { assert_selector ".message[data-message-id]:not([data-pending-message]) .message__body", text: text }
    end

    def panel_width
      evaluate_script("document.querySelector('aside.thread').getBoundingClientRect().width")
    end

    def assert_focus_within(selector)
      page.document.synchronize do
        raise Capybara::ExpectationNotMet, "Expected the focus inside #{selector}" unless evaluate_script("!!document.activeElement?.closest(#{selector.to_json})")
      end
    end

    # As in catching_up_after_a_dropped_connection_test.rb
    def drop_connection
      keep_cable_down
      users(:jz).reset_remote_connections
      assert_no_selector :turbo_cable_stream_source, connected: true
    end

    def restore_connection
      let_cable_up
      assert_selector "aside.thread turbo-cable-stream-source[connected]", visible: :all
    end
end
