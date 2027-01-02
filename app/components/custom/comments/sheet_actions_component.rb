# frozen_string_literal: true

# What stands behind the rating of a comment on the comment sheet: reporting, removing
# one's own comment and, for who moderates, one menu with the two steps of moderation
# (Tobias, 06.12.2026: a menu at the end of the row instead of two grey words). Removing
# the own comment is a right of every citizen and stays a word. The menu is staff only,
# so the user view of the studio hides it.
class Comments::SheetActionsComponent < ApplicationComponent
  attr_reader :comment
  delegate :can?, :current_user, :own_contribution_results_path, to: :helpers

  def initialize(comment)
    @comment = comment
  end

  private

    def own?
      comment.author == current_user
    end

    def removable?
      own? && can?(:hide, comment)
    end

    def hideable?
      !own? && can?(:hide, comment)
    end

    def author_hideable?
      can?(:hide, comment.user)
    end

    def moderation?
      hideable? || author_hideable?
    end

    def menu_id
      "comment-moderation-#{comment.id}"
    end

    def text(key)
      t("custom.shared.comment_sheet.moderation.#{key}")
    end
end
