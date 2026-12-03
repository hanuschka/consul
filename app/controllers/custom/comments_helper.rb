load Rails.root.join("app", "helpers", "comments_helper.rb")

module CommentsHelper
  def hide_comment_replies_by_default?
    if Setting["extended_feature.modulewide.hide_comment_replies_by_default"].present?
      ' js-hide-comment-replies-by-default'
    else
      ''
    end
  end

  # The comment block in the look of the redesigned detail pages: all comments on one
  # sheet, a writing line that opens on click, the rating as two pills. It comes module
  # by module, each with its detail page.
  def comment_sheet?(commentable)
    commentable.is_a?(Proposal)
  end

  # Who is not signed in sees "Reply" too, where signing in is all that is missing. It
  # tells them to sign in or sign up first.
  def comment_sheet_reply_gate?(commentable)
    return false if current_user.present?

    phase = commentable.try(:projekt_phase)

    phase.present? && phase.feature?("resource.show_comments") &&
      phase.permission_problem(nil) == :not_logged_in
  end

  # Back to the comment somebody wanted to answer, once they are signed in.
  def comment_sheet_return_path(comment)
    CGI.escape("#{polymorphic_path(comment.commentable)}##{dom_id(comment)}")
  end

  def comment_sheet_date(comment)
    "#{l(comment.created_at, format: :date_only)}, #{l(comment.created_at, format: "%H:%M")}"
  end

  def comment_sheet_submit_text(parent_id)
    return t("custom.shared.comment_sheet.submit_reply") if parent_id.present?

    @projekt_phase&.comment_form_button.presence || t("custom.shared.comment_sheet.submit")
  end

  def comment_tree_title_text(commentable)
    if commentable.class == Legislation::Question
      t("legislation.questions.comments.comments_title")
    elsif commentable.class == ProjektQuestion
      t("custom.projekts.projekt_questions.comments_title")
    else
      t("comments_helper.comments_title")
    end
  end

  def comment_button_text(parent_id, commentable)
    if commentable.class == Legislation::Question
      parent_id.present? ? t("comments_helper.reply_button") : t("legislation.questions.comments.comment_button")
    elsif commentable.class == ProjektQuestion
      t("custom.projekts.projekt_questions.comments_button")
    else
      parent_id.present? ? t("comments_helper.reply_button") : (@projekt_phase&.comment_form_button.presence || t("comments_helper.comment_button"))
    end
  end

  def commentable_path(comment)
    return page_path(comment.commentable.projekt.page.slug, projekt_phase_id: comment.commentable.projekt_phase.id, anchor: "filter-subnav") if comment.commentable.is_a?(ProjektQuestion)
    return page_path(comment.commentable.projekt.page.slug, projekt_phase_id: comment.commentable.id, anchor: "filter-subnav") if comment.commentable.is_a?(ProjektPhase)

    polymorphic_path(comment.commentable)
  end

  # TODO provide correct return
  def commentable_url(comment)
    if comment.commentable.class.name == "ProjektQuestion"
      return root_url + "/#{comment.commentable.projekt.page.slug}?projekt_phase_id=#{comment.commentable.projekt.question_phase.id}#filter-subnav"
    end

    polymorphic_url(comment.commentable)
  end
end
