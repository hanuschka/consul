class TopicsController < ApplicationController
  include CommentableActions

  before_action :load_community
  before_action :load_topic, only: [:show, :edit, :update, :destroy, :hide, :restore]
  before_action :ensure_communitable_exists

  has_orders %w[most_voted newest oldest], only: :show

  skip_authorization_check only: :show
  load_and_authorize_resource except: :show

  def new
    @topic = Topic.new

    if Setting.new_design_enabled?
      render :new_v2
    else
      render :new
    end
  end

  def create
    @topic = Topic.new(topic_params.merge(author: current_user, community_id: params[:community_id]))
    if @topic.save
      NotificationServices::NewTopicNotifier.new(@topic.id).call
      redirect_to community_path(@community), notice: I18n.t("flash.actions.create.topic")
    else
      render Setting.new_design_enabled? ? :new_v2 : :new
    end
  end

  def show
    @commentable = @topic
    @comment_tree = CommentTree.new(@commentable, params[:page], @current_order)
    set_comment_flags(@comment_tree.comments)

    if Setting.new_design_enabled?
      render :show_new
    else
      render :show
    end
  end

  def edit
  end

  def update
    if @topic.update(topic_params)
      redirect_to community_path(@community), notice: t("flash.actions.update.topic")
    else
      render :edit
    end
  end

  def destroy
    @topic.destroy!
    redirect_to community_path(@community), notice: I18n.t("flash.actions.destroy.topic")
  end

  def hide
    @topic.hide
    redirect_to community_path(@community), notice: I18n.t("custom.topics.hide.success")
  end

  def restore
    @topic.restore
    redirect_to community_topic_path(@community, @topic), notice: I18n.t("custom.topics.restore.success")
  end

  private

    def topic_params
      params.require(:topic).permit(allowed_params)
    end

    def allowed_params
      [:title, :description]
    end

    def load_community
      @community = Community.find(params[:community_id])
    end

    def ensure_communitable_exists
      @communitable_resource =
        if current_user&.administrator?
          Proposal.with_hidden.find_by(community_id: @community.id) ||
            Budget::Investment.with_hidden.find_by(community_id: @community.id)
        else
          @community.communitable
        end

      raise ActiveRecord::RecordNotFound if @communitable_resource.blank?
    end

    def load_topic
      if current_user&.administrator?
        @topic = Topic.with_hidden.find(params[:id])
      else
        @topic = Topic.find(params[:id])
      end
    end
end
