class Messages::ThreadsController < ApplicationController
  include RoomScoped

  before_action :set_message

  def show
    @replies = replies.with_presentation.last_page
  end

  # What an open panel missed while its connection was down, the thread's version of Rooms::RefreshesController:
  # replies created or updated since +since+, and which of the replies it shows were deleted meanwhile.
  def refresh
    last_updated_at = Time.at(0, params[:since].to_i, :millisecond)
    shown_ids = params[:shown].to_s.split(",").map(&:to_i)

    @deleted_reply_ids = shown_ids - replies.where(id: shown_ids).ids
    @new_replies = replies.with_presentation.page_created_since(last_updated_at)
    @updated_replies = replies.without(@new_replies).with_presentation.page_updated_since(last_updated_at)
    @incomplete = replies.created_since(last_updated_at).paged?
  end

  private
    def set_message
      @message = @room.messages.roots.find(params[:message_id])
    end

    def replies
      @room.messages.where(parent_id: @message.id)
    end
end
