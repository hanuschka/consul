load Rails.root.join("app", "controllers", "comments_controller.rb")

class CommentsController < ApplicationController
  include GuestUsers

  before_action :authenticate_user!, only: [:create, :vote], unless: -> { current_user&.guest? }
  before_action :authenticate_user!, only: [:hide]
  before_action :verify_user_can_comment, only: [:create, :vote]

  alias_method :consul_show, :show

  # A comment has no page of its own (Tobias 06.12.2026): links from mails, notifications and the
  # list on a profile lead to the page of its entry, at the comment. Comments of a valuation keep
  # the old page, their entry shows them only to the valuators.
  def show
    @comment = Comment.find(params[:id])
    return consul_show if @comment.valuation

    raise ActiveRecord::RecordNotFound if @comment.commentable.blank?

    # The path of a proposal carries its title.
    if pending_proposal_hidden?(@comment.commentable)
      redirect_to proposals_path, notice: t("proposals.notice.not_public_yet")
    else
      redirect_to comment_page_path(@comment)
    end
  rescue ActionController::UrlGenerationError, NoMethodError
    consul_show
  end

  def create
    if @comment.save
      CommentNotifier.new(comment: @comment).process
      add_notification @comment
      # EvaluationCommentNotifier.new(comment: @comment).process if send_evaluation_notification?
      NotificationServices::NewCommentNotifier.new(@comment.id).call
    else
      render :new
    end
  end

  def vote
    @comment.vote_by(voter: current_user, vote: params[:value])
    @commentable = @comment.commentable

    respond_with(@comment, @commentable)
  end

  private

  def pending_proposal_hidden?(commentable)
    commentable.is_a?(Proposal) && commentable.pending_acceptance_hidden_from?(current_user)
  end

  def comment_page_path(comment)
    path = helpers.commentable_page_path(comment.commentable)
    path.include?("#") ? path : "#{path}##{helpers.dom_id(comment)}"
  end

  def verify_user_can_comment
    commentable = @comment.commentable

    if current_user && !commentable.comments_allowed?(current_user)
      redirect_to polymorphic_path(commentable), alert: t("comments.comments_closed")
    end
  end
end
