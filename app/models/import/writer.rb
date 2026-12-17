# Writes each message once, back-dated and without the notifications a new message sends
class Import::Writer
  Upload = Data.define(:name, :fetch)

  def initialize(room, import:)
    @room, @import = room, import
  end

  # A reply starts with a quote of the message it answers, as replying in Campfire does. A message of a thread (+thread+,
  # the key of the message it hangs from) becomes a reply in that message's thread, unless that message wasn't imported:
  # then it quotes it instead.
  def write(key:, creator:, created_at:, html:, reply_to: nil, thread: nil, files: [], reactions: {})
    @import.progressed

    if Import::Origin.record_for(key).nil? && (html.present? || files.any?)
      attachments = download(files)
      parent = thread_parent(thread)
      body = [ quote(reply_to || (thread unless parent)), html ].join

      begin
        messages = []
        Import::Origin.find_or_create(key) do
          messages = write_messages(creator, created_at, body, attachments, parent)
          boost messages.first, reactions
          messages.first
        end

        messages.select(&:attachment?).each(&:process_attachment)
      ensure
        attachments.each { |_, io| io&.close }
      end
    end
  end

  private
    def download(files)
      files.map do |file|
        [ file.name, file.fetch.call ].tap { @import.progressed }
      end
    end

    def quote(key)
      if key && (message = Import::Origin.record_for(key))
        render "accounts/imports/quote", message: message
      end
    end

    # Only a message of this room that is itself in the timeline can have a thread
    def thread_parent(key)
      if key && (message = Import::Origin.record_for(key)) && message.room_id == @room.id && !message.reply?
        message
      end
    end

    # A reply counts itself on the message it hangs from, which touches it: that one keeps its back-dated time.
    def write_messages(creator, created_at, body, attachments, parent)
      updated_at = parent&.updated_at
      write_each(creator, created_at, body, attachments, parent)
    ensure
      parent&.update_columns(updated_at: updated_at)
    end

    def write_each(creator, created_at, body, attachments, parent)
      messages = []

      if body.present?
        messages << create(creator: creator, created_at: created_at, body: body, parent: parent)
      end

      attachments.each.with_index(1) do |(name, io), offset|
        messages << attach(name, io, creator: creator, created_at: created_at + Rational(offset, 1000), parent: parent)
      end

      messages
    end

    def create(**attributes)
      @room.messages.create!(**attributes, updated_at: attributes[:created_at], imported: true)
    end

    def attach(name, io, **attributes)
      if io && Message.attachment_size_allowed?(io.size)
        create(**attributes, attachment: { io: io, filename: name })
      else
        create(**attributes, body: render("accounts/imports/missing_file", name: name))
      end
    end

    def boost(message, reactions)
      reactions.each do |content, boosters|
        boosters.uniq.each do |booster|
          message.boosts.create!(booster: booster, content: content, created_at: message.created_at, updated_at: message.created_at)
        end
      end
    end

    def render(partial, **locals)
      ApplicationController.render(partial: partial, locals: locals)
    end
end
