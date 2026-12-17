require "application_system_test_case"

# Your own messages sit on the left, like everyone's, on a lighter bubble (own-messages.css).
class OwnMessagesTest < ApplicationSystemTestCase
  setup do
    @room = rooms(:designers)
    @parent = messages(:third) # JZ's, so it is mine; messages(:second) is David's
    @theirs = messages(:second)
    sign_in "jz@37signals.com"
  end

  test "in the room, my message is on the left with its avatar and name, like someone else's, and its bubble is lighter" do
    join_room @room

    assert_selector "##{dom_id(@parent)}.message--me"
    assert_same_side @parent, @theirs
    assert_lighter_bubble @parent, than: @theirs
  end

  test "in the thread panel too, and a message I just sent stays on the left" do
    mine = @room.messages.create!(body: "Mine in the thread", parent: @parent, creator: users(:jz))
    theirs = @room.messages.create!(body: "Theirs in the thread", parent: @parent, creator: users(:kevin))
    join_room @room
    within_message(@parent) { find(".message__thread-btn", visible: :all).click }
    assert_selector "aside.thread ##{dom_id(mine)}.message--me"

    assert_same_side mine, theirs
    assert_lighter_bubble mine, than: theirs

    find("aside.thread .thread__composer lexxy-editor .lexxy-editor__content").click
    find("aside.thread .thread__composer lexxy-editor .lexxy-editor__content").send_keys "Just sent", :enter
    assert_selector "aside.thread .message--me:not([data-pending-message]) .message__body", text: "Just sent"
    just_sent = all("aside.thread .message--me").last
    assert_same_side just_sent[:id], theirs
  end

  test "the dark scheme keeps my bubble lighter and on the same side" do
    join_room @room
    execute_script "document.documentElement.dataset.colorScheme = 'dark'"

    assert_lighter_bubble @parent, than: @theirs
    assert_in_delta bubble_left(@theirs), bubble_left(@parent), 1
  end

  test "a highlighted mention keeps its red on my own message" do
    join_room @room
    execute_script "document.getElementById('#{dom_id(@parent)}').classList.add('message--mentioned')" # what the formatter does for a mention of me

    page.document.synchronize do # the background is animated
      red, green, = bubble_rgb(@parent)
      raise Capybara::ExpectationNotMet, "the bubble isn't red: #{[ red, green ]}" unless red > green + 5
    end
  end

  test "the avatar comes first, then the bubble, as for everyone" do
    join_room @room

    assert_operator left_of(@parent, ".message__avatar"), :<, bubble_left(@parent)
  end

  private
    def assert_same_side(mine, theirs)
      assert_in_delta left_of(mine, ".message__avatar"), left_of(theirs, ".message__avatar"), 1
      assert_in_delta left_of(mine, ".message__body-content"), left_of(theirs, ".message__body-content"), 1
      assert_in_delta left_of(mine, ".message__author"), left_of(theirs, ".message__author"), 1
    end

    def left_of(message, selector)
      id = message.respond_to?(:id) ? dom_id(message) : message
      evaluate_script("document.querySelector('##{id} #{selector}').getBoundingClientRect().left")
    end

    def bubble_left(message) = left_of(message, ".message__body-content")

    # Waits: a colour scheme change is animated
    def assert_lighter_bubble(mine, than:)
      page.document.synchronize do
        raise Capybara::ExpectationNotMet, "#{lightness(mine)} is not lighter than #{lightness(than)}" unless lightness(mine) > lightness(than)
      end
    end

    # The bubble's background as 0-255 red, green, blue: the browser reports it in whatever notation CSS used, so paint it
    # on a canvas pixel to read it back the same way every time.
    def bubble_rgb(message)
      id = message.respond_to?(:id) ? dom_id(message) : message
      evaluate_script(<<~JS)
        (() => {
          const color = getComputedStyle(document.querySelector('##{id} .message__body-content')).backgroundColor
          const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d")
          context.fillStyle = color
          context.fillRect(0, 0, 1, 1)
          return Array.from(context.getImageData(0, 0, 1, 1).data).slice(0, 3)
        })()
      JS
    end

    def lightness(message) = bubble_rgb(message).sum / 3
end
