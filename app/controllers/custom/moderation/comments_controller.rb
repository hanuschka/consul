load Rails.root.join("app", "controllers", "moderation", "comments_controller.rb")

class Moderation::CommentsController < Moderation::BaseController
  has_filters %w[all unseen seen], only: :index

  # The answer puts the comment back on the comment sheet without its text, with the
  # replies it had: they need their commentable and the flags of who moderates.
  def hide
    super
    @commentable = @comment.commentable
    set_comment_flags(@comment.subtree)
  end
end
