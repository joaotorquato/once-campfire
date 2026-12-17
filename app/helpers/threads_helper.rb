module ThreadsHelper
  # Data attributes for the thread panel's composer: the room composer's behaviour (rich text, files, voice notes),
  # pointed at the thread's own message list, with its own draft.
  def thread_composer_data(room, parent)
    {
      controller: "composer",
      action: "paste->composer#pasteFiles lexxy:file-accept->composer#preventAttachment " \
              "refresh-room:online@window->composer#online refresh-room:offline@window->composer#offline",
      composer_messages_outlet: "##{dom_id(parent, :thread_area)}",
      composer_audio_recorder_outlet: "##{dom_id(parent, :thread_composer)} [data-controller~='audio-recorder']",
      composer_toolbar_class: "composer--rich-text",
      composer_room_id_value: room.id,
      composer_draft_key_value: "thread-draft-#{parent.id}",
      composer_max_attachment_size_value: Message.max_attachment_size,
      composer_max_attachment_size_label_value: Message.human_max_attachment_size
    }
  end
end
