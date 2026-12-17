require "application_system_test_case"

class CompactMessagesTest < ApplicationSystemTestCase
  setup do
    minute = 3.minutes.ago.beginning_of_minute
    room = rooms(:designers)
    @first = room.messages.create!(body: "First in the minute", creator: users(:kevin), created_at: minute + 5.seconds)
    @same_minute = room.messages.create!(body: "Same minute", creator: users(:kevin), created_at: minute + 20.seconds)
    @next_minute = room.messages.create!(body: "Next minute", creator: users(:kevin), created_at: minute + 65.seconds)

    sign_in "jz@37signals.com"
    join_room room
  end

  test "the time hides for a message sent in the same minute as the one before, and shows again the next minute" do
    assert_selector "##{dom_id(@same_minute)}.message--same-minute"
    assert_no_selector "##{dom_id(@same_minute)} .message__permalink", visible: true
    assert_no_selector "##{dom_id(@next_minute)}.message--same-minute"
    assert_selector "##{dom_id(@next_minute)} .message__permalink", visible: true
  end

  test "on a narrow screen a threaded message keeps its heading, where its options button is" do
    assert_no_selector "##{dom_id(@same_minute)} .message__meta", visible: true

    page.driver.browser.manage.window.resize_to(500, 900)

    assert_selector "##{dom_id(@same_minute)}.message--threaded .message__meta", visible: true
  ensure
    page.driver.browser.manage.window.resize_to(1400, 1400)
  end
end
