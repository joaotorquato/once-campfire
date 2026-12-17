require "application_system_test_case"

# Enter sends, so Shift+Enter is how a message gets more lines (initializers/markdown_newline.js): each one starts a new
# block, so markdown typed on it (lists, quotes, fences) becomes the block it stands for, and the message shows it indented.
class MarkdownMessagesTest < ApplicationSystemTestCase
  MARKDOWN = [
    "# Plan", "- first", "- second", :tab, "nested", [ :shift, :tab ], "- third", "", "1. one", "2. two", "", "> quoted", "", "```", "def a", "  b"
  ]

  setup do
    @room = rooms(:designers)
    @parent = messages(:third)
    sign_in "jz@37signals.com"
    join_room @room
  end

  test "markdown typed in the room becomes lists, nested lists, a quote and a code block that keeps its spaces" do
    type_markdown composer_editor
    composer_editor.send_keys :enter

    assert_markdown_rendered ".messages:not(.thread__messages)"
  end

  test "the same in a thread reply" do
    open_thread @parent
    type_markdown thread_editor
    thread_editor.send_keys :enter

    assert_markdown_rendered ".thread__messages"
    assert_no_selector ".messages:not(.thread__messages) pre"
  end

  test "Shift+Enter starts a new paragraph without sending, and Enter sends the lot" do
    composer_editor.click
    composer_editor.send_keys "first line", [ :shift, :enter ], "second line"

    assert_selector "#composer .lexxy-editor__content p", count: 2
    assert_no_selector ".message__body", text: "second line"

    composer_editor.send_keys :enter

    assert_selector ".message__body p", text: "first line"
    assert_selector ".message__body p", text: "second line"
  end

  test "an empty list item ends the list, and a code block takes a new line on Shift+Enter" do
    composer_editor.click
    composer_editor.send_keys "- item", [ :shift, :enter ], [ :shift, :enter ], "after the list"
    assert_selector "#composer .lexxy-editor__content ul li", count: 1
    assert_selector "#composer .lexxy-editor__content p", text: "after the list"
  end

  test "markdown can be edited in place too" do
    mine = @room.messages.create!(body: "plain", creator: users(:jz))
    join_room @room
    within_message(mine) do
      reveal_message_actions
      find(".message__edit-btn").click
      editor = find("lexxy-editor .lexxy-editor__content")
      editor.click
      editor.send_keys :end, [ :shift, :enter ], "- listed", [ :shift, :enter ], "- twice"
      assert_selector "lexxy-editor ul li", count: 2
    end
  end

  private
    def type_markdown(editor)
      editor.click
      MARKDOWN.each do |step|
        step == "" ? editor.send_keys([ :shift, :enter ]) : editor.send_keys(*Array(step))
        editor.send_keys([ :shift, :enter ]) if step.is_a?(String) && step != "" && step != MARKDOWN.last
      end
    end

    # The message the server confirmed (not the placeholder the browser shows while it sends)
    def assert_markdown_rendered(list)
      assert_selector "#{list} > .message:not([data-pending-message]) pre"
      id = evaluate_script("[...document.querySelectorAll('#{list} > .message:not([data-pending-message])')].at(-1).id")

      within "##{id}" do
        assert_selector "h1", text: "Plan"
        assert_selector "ul > li", text: "first"
        assert_selector "ul ul > li", text: "nested" # nested, not a flat list
        assert_selector "ul > li", text: "third"
        assert_selector "ol > li", count: 2
        assert_selector "blockquote", text: "quoted"
        assert_equal "def a\n  b", find("pre").text, "the code block keeps its spaces and line break"
      end

      assert evaluate_script("(() => { const b = document.getElementById('#{id}'); const left = e => e.getBoundingClientRect().left; return left(b.querySelector('ul ul > li')) > left(b.querySelector('ul > li')) })()"),
        "the nested item is indented further than its parent"
    end

    def open_thread(message)
      within_message(message) { find(".message__thread-btn", visible: :all).click }
      assert_selector "aside.thread .thread__composer"
      assert_selector "aside.thread turbo-cable-stream-source[connected]", visible: :all
    end

    def thread_editor = find("aside.thread .thread__composer lexxy-editor .lexxy-editor__content")
end
