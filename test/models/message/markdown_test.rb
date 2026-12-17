require "test_helper"

# What the editor produces for markdown (lists, nested lists, quotes, fences) is stored and read back as written:
# nesting and the spaces of a code block survive, in the room and in a thread.
class Message::MarkdownTest < ActiveSupport::TestCase
  CODE = "def a\n  if b\n    c\n  end\nend"
  HTML = [
    "<h1>Plan</h1><ul><li>first<ul><li>nested<ul><li>deeper</li></ul></li></ul></li><li>second</li></ul>",
    "<ol><li>one</li><li>two</li></ol><blockquote><p>quoted</p></blockquote>",
    %(<p><strong>bold</strong> <em>it</em> <code>code</code> <a href="https://example.com">link</a></p>),
    %(<pre data-language="ruby">#{CODE}</pre>)
  ].join

  setup { @room = rooms(:designers) }

  test "nesting and formatting are kept in a message and in a reply" do
    [ nil, messages(:first) ].each do |parent|
      message = @room.messages.create!(body: HTML, parent: parent, creator: users(:david)).reload
      html = message.body.to_s

      assert_includes html, "<ul><li>first<ul><li>nested<ul><li>deeper</li></ul></li></ul></li><li>second</li></ul>"
      assert_includes html, "<ol><li>one</li><li>two</li></ol>"
      assert_includes html, "<blockquote><p>quoted</p></blockquote>"
      assert_includes html, "<strong>bold</strong>"
      assert_includes html, %(href="https://example.com")
    end
  end

  test "a code block keeps its indentation and line breaks" do
    message = @room.messages.create!(body: HTML, creator: users(:david)).reload

    code = Nokogiri::HTML.fragment(message.body.to_s).at_css("pre").text
    assert_equal CODE, code
  end

  test "the text of a message with lists and a quote reads in order, for search and notifications" do
    message = @room.messages.create!(body: HTML, creator: users(:david)).reload

    text = message.plain_text_body
    assert_operator text.index("first"), :<, text.index("nested")
    assert_operator text.index("nested"), :<, text.index("second")
    assert_includes text, "quoted"
    assert_includes text, "def a"
  end
end
