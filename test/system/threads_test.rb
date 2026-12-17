require "application_system_test_case"

class ThreadsTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
    @room = rooms(:designers)
    @parent = messages(:first)
  end

  test "replying in a thread shows the reply in the panel and updates the chip in the room" do
    join_room @room
    open_thread @parent

    type_in_thread "First reply"
    press_in_thread :enter

    assert_selector ".thread__messages .message__body", text: "First reply"
    assert_selector "#message_#{@parent.id} .thread-chip", text: /1 reply/
    assert_no_selector ".messages:not(.thread__messages) .message__body", text: "First reply"
  end

  test "escape closes an open edit first, and the panel on the second press" do
    reply = create_reply "Edit me"
    join_room @room
    open_thread @parent

    within_message(reply) do
      reveal_message_actions
      click_on "Edit"
    end
    assert_selector ".message__body-content--editing"

    find(".message__body-content--editing lexxy-editor .lexxy-editor__content").send_keys :escape
    assert_no_selector ".message__body-content--editing"
    assert_selector "aside.thread"

    press_in_thread :escape
    assert_no_selector "aside.thread"
  end

  test "arrow up in the thread edits the thread's last message, not the room's" do
    reply = create_reply "Last one in the thread"
    join_room @room
    open_thread @parent

    thread_editor.click
    press_in_thread :up

    assert_selector "#message_#{reply.id} .message__body-content--editing"
    assert_no_selector "#message_#{messages(:third).id} .message__body-content--editing", visible: :all
  end

  test "enter in the room's composer keeps the focus there while a thread is open" do
    join_room @room
    open_thread @parent

    type_in_composer "Hello room"
    press_in_composer :enter

    assert_message_text "Hello room"
    assert evaluate_script("!!document.activeElement.closest('#composer')"), "focus should stay in the room's composer"
    assert_not evaluate_script("!!document.activeElement.closest('.thread')")
  end

  test "Reply quotes a message into the composer it belongs to" do
    reply = create_reply "Quote this thread reply"
    join_room @room

    within_message(messages(:second)) { find(".message__reply-btn", visible: :all).click }
    assert_composer_text messages(:second).plain_text_body

    open_thread @parent
    within_message(reply) { find(".message__reply-btn", visible: :all).click }
    assert_selector "#{thread_composer} lexxy-editor .lexxy-editor__content", text: "Quote this thread reply"
  end

  test "a message sent in the same minute as the previous one shows no time" do
    first = @room.messages.create!(body: "Same minute A", creator: users(:david), created_at: Time.current.beginning_of_minute - 3.minutes + 5.seconds)
    second = @room.messages.create!(body: "Same minute B", creator: users(:david), created_at: first.created_at + 30.seconds)
    third = @room.messages.create!(body: "Next minute", creator: users(:jason), created_at: first.created_at + 90.seconds)

    join_room @room

    within_message(first) { assert_selector ".message__permalink" }
    assert_selector "#message_#{second.id}.message--same-minute", visible: :all
    within_message(second) { assert_no_selector ".message__permalink", visible: true }
    assert_no_selector "#message_#{third.id}.message--same-minute", visible: :all
    within_message(third) { assert_selector ".message__permalink" }
  end

  test "the panel can be resized from the keyboard and remembers its width" do
    join_room @room
    open_thread @parent
    before = thread_width

    # One key at a time: each step starts from the width the panel has by then.
    find(".thread__resize").send_keys :left
    assert_thread_width before + 32
    find(".thread__resize").send_keys :left
    assert_thread_width before + 64
    assert_in_delta before + 64, evaluate_script("localStorage.getItem('thread-width')").to_i, 2

    join_room @room
    open_thread @parent
    assert_thread_width before + 64
  end

  private
    def thread_composer = ".thread__composer"

    def thread_width = evaluate_script("document.querySelector('aside.thread').getBoundingClientRect().width")

    def assert_thread_width(expected)
      page.document.synchronize do
        raise Capybara::ExpectationNotMet, "thread is #{thread_width}px wide, expected #{expected}px" unless (thread_width - expected).abs <= 2
      end
    end

    def create_reply(body)
      @room.messages.create!(body: body, parent: @parent, creator: users(:jz))
    end

    def open_thread(message)
      within_message(message) { find(".message__thread-btn", visible: :all).click }
      assert_selector "aside.thread #{thread_composer}"
    end

    def thread_editor = find("#{thread_composer} lexxy-editor .lexxy-editor__content")

    def type_in_thread(text)
      thread_editor.click
      thread_editor.send_keys text
    end

    def press_in_thread(*keys) = thread_editor.send_keys(*keys)
end
