require "application_system_test_case"

class JoiningVoiceTest < ApplicationSystemTestCase
  setup do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://127.0.0.1:9")

    sign_in "jz@37signals.com"
    join_room rooms(:designers)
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
      accept_alert(/Could not join voice/) { find(".room-row__voice").click }
    end

    assert_no_selector "#voice", visible: true
    assert_no_selector "##{dom_id(rooms(:designers), :list)}[data-voice-connected]"
  end
end
