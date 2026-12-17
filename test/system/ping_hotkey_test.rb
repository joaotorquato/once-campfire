require "application_system_test_case"

class PingHotkeyTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
    join_room rooms(:designers)
  end

  test "Ctrl+K starts a Ping" do
    find("body").send_keys [ :control, "k" ]

    assert_selector "#ping_people"
  end

  test "with text selected in the composer, Ctrl+K stays the editor's link shortcut" do
    type_in_composer "make me a link"
    press_in_composer [ :control, "a" ]
    press_in_composer [ :control, "k" ]

    assert_no_selector "#ping_people"
    assert_composer_text "make me a link"
  end
end
