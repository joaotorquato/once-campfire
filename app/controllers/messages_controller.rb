class MessagesController < ApplicationController
  include ActiveStorage::SetCurrent, RoomScoped

  before_action :set_room, except: :create
  before_action :set_message, only: %i[ show edit update destroy ]
  before_action :ensure_can_administer, only: %i[ edit update destroy ]
  around_action :cache_read_response, only: :index

  layout false, only: :index

  def index
    @messages = find_paged_messages

    if @messages.any?
      body = render_to_string(:index)
      # Creator, body and boost edits can change HTML without touching messages.
      fresh_when etag: Digest::SHA256.hexdigest(body), template: false
      unless performed?
        response.content_type = "text/html"
        self.response_body = body
      end
    else
      head :no_content
    end
  end

  def create
    set_room
    @message = @room.messages.create_with_attachment!(message_params)
    @message.association(:boosts).target = []

    # Both deliveries contain the same token-free, viewer-independent markup.
    @message_html = render_to_string partial: "messages/message", formats: :html, locals: { message: @message }
    return create_reply if @message.reply?

    @message.broadcast_create(html: @message_html)
    deliver_webhooks_to_bots
  rescue ActiveRecord::RecordNotFound
    render action: :room_not_found, status: :not_found
  rescue ActiveRecord::RecordInvalid => error
    render plain: error.record.errors.full_messages.to_sentence, status: :unprocessable_content
  end

  def show
  end

  def edit
  end

  def update
    text_before = @message.body.to_plain_text.squish
    @message.assign_attributes(message_params)
    @message.edited_at = Time.current if @message.body.to_plain_text.squish != text_before # Only a change of text counts; bots and imports go elsewhere
    @message.save!

    @message.broadcast_replace_to *@message.broadcast_streamables, target: [ @message, :presentation ], partial: "messages/presentation", attributes: { maintain_scroll: true }
    @message.broadcast_action_to *@message.broadcast_streamables, action: :replace, target: [ @message, :edited ], partial: "messages/edited"
    @message.broadcast_thread_parent_replace unless @message.reply?

    respond_to do |format|
      format.html { redirect_to room_message_url(@room, @message) }
      format.json { render :show }
    end
  end

  def destroy
    @message.destroy
    @message.broadcast_remove
    @message.broadcast_thread_parent_gone unless @message.reply?
    broadcast_thread_chip(@message.parent.reload) if @message.reply?
  end

  private
    def set_message
      @message = @room.messages.find(params[:id])
    end

    def ensure_can_administer
      head :forbidden unless Current.user.can_administer?(@message)
    end


    def find_paged_messages
      # The thread panel pages through its replies, the room through its root messages.
      scope = params[:parent_id].present? ? @room.messages.where(parent_id: params[:parent_id]) : @room.messages.roots

      case
      when params[:before].present?
        scope.with_presentation.page_before(@room.messages.find(params[:before]))
      when params[:after].present?
        scope.with_presentation.page_after(@room.messages.find(params[:after]))
      else
        scope.with_presentation.last_page
      end
    end


    def message_params
      params.require(:message).permit(:body, :attachment, :client_message_id, :parent_id)
    end

    # Replies live in their thread: not in the room timeline, no unread fan-out.
    def create_reply
      parent = @message.parent
      target = helpers.dom_id(parent, :thread_messages)

      @message.broadcast_append_to parent, :thread, target: target, html: @message_html
      broadcast_thread_chip(parent)
      deliver_webhooks_to_bots
      render_reply target
    end

    def render_reply(target)
      render turbo_stream: turbo_stream.append(target, @message_html)
    end

    def broadcast_thread_chip(parent)
      parent.broadcast_replace_to @room, :messages, target: helpers.dom_id(parent, :thread_chip), partial: "messages/thread_chip", locals: { message: parent }
    end


    def deliver_webhooks_to_bots
      bots_eligible_for_webhook.excluding(@message.creator).each { |bot| bot.deliver_webhook_later(@message) }
    end

    def bots_eligible_for_webhook
      @room.direct? ? @room.users.active_bots : @message.mentionees.active_bots
    end
end
