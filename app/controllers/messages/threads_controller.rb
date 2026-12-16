class Messages::ThreadsController < ApplicationController
  include RoomScoped

  def show
    @message = @room.messages.roots.find(params[:message_id])
    @replies = @message.replies.with_creator
  end
end
