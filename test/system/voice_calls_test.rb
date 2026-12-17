require "application_system_test_case"

# The call UI against a fake livekit-client (test/javascript/livekit_client_fake.js): the server side is real, the media isn't.
class VoiceCallsTest < ApplicationSystemTestCase
  setup do
    Voice.stubs(api_key: "key", api_secret: "secret-secret-secret-secret-secret", url: "ws://127.0.0.1:9")
    @designers, @hq = rooms(:designers), rooms(:hq)

    sign_in "jz@37signals.com"
    open_room @designers
  end

  test "the voice button is a toggle: pressed and named for what pressing it does, once connected" do
    assert_selector voice_button(@designers) + "[aria-pressed=false][title='Join voice in Designers']", visible: :all
    assert_equal "Join voice in Designers", find(voice_button(@designers), visible: :all).text(:all)

    join_voice @designers

    assert_selector voice_button(@designers) + "[aria-pressed=true][title='Leave voice in Designers']", visible: :all
    assert_equal "Leave voice in Designers", find(voice_button(@designers), visible: :all).text(:all)
    assert_selector "[data-voice-state]", text: "Voice connected"

    find("##{dom_id(@designers, :list)}").hover
    find(voice_button(@designers)).click
    assert_no_selector "#voice", visible: true
    assert_selector voice_button(@designers) + "[aria-pressed=false]", visible: :all
  end

  test "the dock's buttons say what they are, and mute is a toggle" do
    join_voice @designers

    assert_selector "[data-act=mute][aria-pressed=false][aria-label=Mute]"
    find("[data-act=mute]").click
    assert_selector "[data-act=mute][aria-pressed=true][aria-label=Unmute]"
    assert_selector "[data-act=leave][aria-label=Disconnect]"
  end

  test "the dock says it is reconnecting while the connection is lost, and goes back to connected" do
    join_voice @designers

    execute_script "window.__livekit.emit('Reconnecting')"
    assert_selector "[data-voice-state]", text: "Reconnecting…"
    assert_selector ".vd-live.is-reconnecting"

    execute_script "window.__livekit.emit('Reconnected')"
    assert_selector "[data-voice-state]", text: "Voice connected"
    assert_no_selector ".vd-live.is-reconnecting"
  end

  test "when the call can't be joined you're told on screen, not with a browser alert, and the notice can be dismissed" do
    execute_script <<~JS
      const original = window.fetch
      window.fetch = (input, init) => String(input?.url || input).match(/\\/rooms\\/\\d+\\/voice$/) ? Promise.resolve(new Response(null, { status: 503 })) : original(input, init)
    JS

    join_voice @designers, expect_dock: false

    assert_selector "#voice .vd-notice[role=alert]", text: "Could not join voice"
    assert_selector voice_button(@designers) + "[aria-pressed=false]", visible: :all
    find("#voice [data-act=dismiss]").click
    assert_no_selector "#voice", visible: true
  end

  test "a blocked microphone is explained, and you aren't left connected" do
    execute_script "window.__livekit.denyMicrophone = true"

    join_voice @designers, expect_dock: false

    assert_selector "#voice .vd-notice", text: /microphone/i
    assert_no_selector "[data-voice-state]"
    assert_selector voice_button(@designers) + "[aria-pressed=false]", visible: :all
  end

  test "being taken out of the call by the server is explained" do
    join_voice @designers

    execute_script "window.__livekit.emit('Disconnected', 4)"

    assert_selector "#voice .vd-notice", text: "You were removed from the call"
    assert_no_selector "[data-voice-state]"
  end

  test "someone else in the call shows up, with their voice subscribed" do
    join_voice @designers

    execute_script "window.__livekit.join({ identity: 'u#{users(:david).id}-abc', name: 'David', metadata: { id: #{users(:david).id} } })"

    assert_selector ".vd-people li", count: 2
    assert_selector ".vd-people .vd-name", text: "David"
    assert evaluate_script("window.__livekit.subscriptions.some(s => s.identity == 'u#{users(:david).id}-abc' && s.source == 'microphone' && s.on)")
  end

  test "the same person in another tab is not listed twice, and their voice isn't played back to them" do
    join_voice @designers

    execute_script "window.__livekit.join({ identity: 'u#{users(:jz).id}-other', name: 'JZ', metadata: { id: #{users(:jz).id} } })"
    execute_script "window.__livekit.join({ identity: 'u#{users(:david).id}-abc', name: 'David', metadata: { id: #{users(:david).id} } })"

    assert_selector ".vd-people li", count: 2 # you and David
    assert_selector ".vd-people .vd-name", text: "You", count: 1
    assert_not evaluate_script("window.__livekit.subscriptions.some(s => s.identity == 'u#{users(:jz).id}-other')")
  end

  test "screen sharing is offered where the browser can capture a screen, and left out where it can't" do
    join_voice @designers
    assert_selector "[data-act=share][aria-pressed=false]"

    execute_script "navigator.mediaDevices.getDisplayMedia = undefined"
    execute_script "window.__livekit.emit('Reconnecting'); window.__livekit.emit('Reconnected')" # any change re-renders the dock
    assert_no_selector "[data-act=share]"
  end

  test "the call goes on while you move between rooms, and joining another call leaves the first" do
    join_voice @designers
    assert_selector "[data-voice-state]", text: "Voice connected"
    assert_selector ".vd-title small", text: "Designers"

    find("##{dom_id(@hq, :list)} a.room").click # a Turbo visit, not a page load: the dock is permanent
    assert_current_path room_path(@hq)
    assert_selector ".vd-title small", text: "Designers"
    assert_equal 0, evaluate_script("window.__livekit.disconnects")
    assert_equal 1, evaluate_script("window.__livekit.rooms.length")

    join_voice @hq
    assert_selector ".vd-title small", text: "HQ"
    assert_equal 1, evaluate_script("window.__livekit.disconnects")
    assert_equal 2, evaluate_script("window.__livekit.rooms.length")
    assert_selector voice_button(@designers) + "[aria-pressed=false]", visible: :all
    assert_selector voice_button(@hq) + "[aria-pressed=true]", visible: :all
  end

  private
    def voice_button(room) = "##{dom_id(room, :list)} .room-row__voice"

    def open_room(room)
      visit room_url(room)
      wait_for_sidebar_reload
      assert_selector :turbo_cable_stream_source, connected: true, minimum: 3
    end

    def join_voice(room, expect_dock: true)
      find("##{dom_id(room, :list)}").hover
      find(voice_button(room)).click
      assert_selector "[data-voice-state]" if expect_dock
    end
end
