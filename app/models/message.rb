class Message < ApplicationRecord
  include Attachment, Broadcasts, Mentionee, Pagination, PlayableVideo, Searchable

  belongs_to :room, touch: true
  belongs_to :creator, class_name: "User", default: -> { Current.user }

  has_many :boosts, dependent: :destroy

  # Thread: a reply is a message whose parent is a message in the main timeline (one level only).
  belongs_to :parent, class_name: "Message", optional: true, counter_cache: :replies_count, touch: true
  has_many :replies, -> { ordered }, class_name: "Message", foreign_key: :parent_id, inverse_of: :parent, dependent: :destroy
  validates :parent, presence: { message: "is gone: the message was deleted" }, if: :parent_id?
  validate :parent_is_a_root_in_the_same_room, if: :parent

  has_rich_text :body

  attribute :imported, :boolean, default: false

  before_create -> { self.client_message_id ||= Random.uuid } # Bots don't care
  # Run after Action Text and Active Storage autosave, while creation is still atomic.
  after_save :record_creation, if: :previously_new_record?
  # A reply doesn't mark the room unread, but it does notify the thread's participants, the people it mentions and the
  # other side of a direct (see Room::MessagePusher).
  after_create_commit -> { room.push_later(self) }, unless: :imported?

  scope :ordered, -> { order(:created_at) }
  scope :roots, -> { where(parent_id: nil) }
  scope :with_creator, -> { preload(creator: :avatar_attachment) }
  scope :with_attachment_details, -> {
    with_rich_text_body_and_embeds.with_attached_attachment.with_attached_playable_video
      .includes(attachment_blob: :variant_records)
  }
  scope :with_boosts, -> { includes(boosts: { booster: :avatar_attachment }) }
  scope :with_presentation, -> { with_creator.with_attachment_details.with_boosts.preload(:room, parent: :creator) }

  def reply?
    parent_id.present?
  end

  # Up to +limit+ people who replied, most recent first (for the thread chip).
  def reply_participants(limit = 3)
    ids = replies.reorder(created_at: :desc).pluck(:creator_id).uniq.first(limit)
    users = User.where(id: ids).preload(:avatar_attachment).index_by(&:id)
    ids.filter_map { |id| users[id] }
  end

  # Who is in the thread: the author of the message and everyone who replied.
  def thread_participant_ids
    ([ creator_id ] + replies.reorder(nil).distinct.pluck(:creator_id)).uniq
  end

  def last_reply_at
    replies.maximum(:created_at)
  end

  def plain_text_body
    content = body.body
    text = if content && content.fragment.find_all(ActionText::Attachment.tag_name).empty?
      # ActionText::Content#to_plain_text duplicates the fragment to replace
      # attachments. Without them, reuse its native Fragment conversion instead.
      content.fragment.to_plain_text.dup
    else
      body.to_plain_text
    end
    text.presence || attachment&.filename&.to_s || ""
  end

  def content_type
    case
    when attachment?    then "attachment"
    when sound.present? then "sound"
    else                     "text"
    end.inquiry
  end

  def sound
    plain_text_body.match(/\A\/play (?<name>\w+)\z/) do |match|
      Sound.find_by_name match[:name]
    end
  end

  private
    def record_creation
      create_in_index
      room.unread_memberships(self) unless imported? || reply?
    end

    def parent_is_a_root_in_the_same_room
      errors.add :parent, "must be a message in this room" unless parent.room_id == room_id
      errors.add :parent, "can't be a reply" if parent.reply?
    end
end
