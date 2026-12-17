class Messages::ByBotsController < MessagesController
  include RawRequestBody

  allow_bot_access only: %i[ index create update destroy ]

  before_action :set_room
  before_action :set_message, only: %i[ update destroy ]
  before_action :ensure_can_administer, only: %i[ update destroy ]
  before_action :ensure_body_or_attachment_present, only: %i[ create update ]

  def index
    @messages = find_paged_messages
    set_pagination_headers
  end

  def create
    super
    head :created, location: message_url(@message) unless performed?
  end

  def destroy
    super
    head :no_content
  end

  private
    # A bot reads and answers a thread with parent_id, as the panel does: nothing to render for it.
    def render_reply(target)
    end

    def set_room
      @room = Current.user.rooms.find_by(id: params[:room_id])

      head :not_found unless @room
    end

    def ensure_body_or_attachment_present
      if params[:attachment].blank? && raw_request_body.blank?
        head :unprocessable_content
      end
    end

    def set_pagination_headers
      headers["X-Total-Count"] = total_count.to_s

      if next_page = next_page_params
        headers["Link"] = %(<#{url_for(next_page)}>; rel="next")
      end
    end

    # The room's messages in the timeline, or the replies in the thread being read. The room's counter includes the
    # replies of every thread; they are only taken off when there are some, so a room without threads is still one read.
    def total_count
      if params[:parent_id].present?
        thread_messages.count
      elsif @room.messages.where.not(parent_id: nil).exists?
        @room.messages_count - @room.messages.where.not(parent_id: nil).count
      else
        @room.messages_count
      end
    end

    def thread_messages
      params[:parent_id].present? ? @room.messages.where(parent_id: params[:parent_id]) : @room.messages.roots
    end

    def next_page_params
      if @messages.any?
        if params[:after].present?
          { after: @messages.last.id } if thread_messages.after(@messages.last).exists?
        else
          { before: @messages.first.id } if thread_messages.before(@messages.first).exists?
        end
      end
    end

    def message_params
      if params[:attachment]
        params.permit(:attachment, :parent_id)
      else
        { body: raw_request_body, parent_id: params[:parent_id].presence }
      end
    end
end
