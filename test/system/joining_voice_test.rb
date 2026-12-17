require "application_system_test_case"

class JoiningVoiceTest < ApplicationSystemTestCase
  setup do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://127.0.0.1:9")

    sign_in "jz@37signals.com"
    # Not join_room: with voice on, the sidebar also subscribes to each room's voice stream, so there are more than the 3 it counts.
    visit room_url(rooms(:designers))
    wait_for_sidebar_reload
    assert_selector :turbo_cable_stream_source, connected: true, minimum: 3
  end

  test "when the server can't give a call, you're told and the dock doesn't stay up as connected" do
    # The server's answer when voice isn't available (Rooms::VoicesController).
    execute_script <<~JS
      const fetch = window.fetch
      window.fetch = (input, init) => String(input?.url || input).match(/\\/rooms\\/\\d+\\/voice$/)
        ? Promise.resolve(new Response(null, { status: 503 }))
        : fetch(input, init)
    JS

    within("##{dom_id(rooms(:designers), :list)}") do
      find(".room").hover
      find(".room-row__voice").click
    end

    assert_selector "#voice .vd-notice", text: "Could not join voice" # on screen, not a browser alert
    assert_no_selector "[data-voice-state]"
    assert_no_selector "##{dom_id(rooms(:designers), :list)}[data-voice-connected]"
  end
end
