class Messages::ThreadsController < ApplicationController
  include RoomScoped

  def show
    @message = @room.messages.roots.find(params[:message_id])
    @replies = @room.messages.where(parent_id: @message.id).with_presentation.last_page
  end
end
