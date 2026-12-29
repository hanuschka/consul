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
  # sheet, a writing line that opens on click, the rating as two pills. Every module that
  # shows its comments through Shared::NewCommentsComponent has it, the commented passages of
  # the text participation on the project page as well (galerie/textbeteiligung). The other
  # parts of the old legislation processes keep their own comment views.
  def comment_sheet?(commentable)
    return dt_legislation_comment_sheet? if commentable.is_a?(Legislation::Annotation)

    !commentable.class.name.start_with?("Legislation::")
  end

  # The comments of a passage: in that look on the project page and in its column (header
  # X-Dt-Text, App.DtLegislationText); the pages of the old design under /legislation keep theirs.
  def dt_legislation_comment_sheet?
    !controller_path.start_with?("legislation/") || request.headers["X-Dt-Text"].present?
  end

  # One comment in that look. The internal comments of the valuation stand in the
  # backend, in the frame they always had.
  def sheet_comment?(comment)
    comment_sheet?(comment.commentable) && !comment.valuation?
  end

  # Who is not signed in sees "Reply" too, where signing in is all that is missing. It
  # tells them to sign in or sign up first.
  def comment_sheet_reply_gate?(commentable)
    return false if current_user.present?
    return commentable.permission_problem(nil) == :not_logged_in if commentable.is_a?(ProjektPhase)

    phase = commentable.try(:projekt_phase)

    # A module without phases (ideas, reports, topics): whoever is signed in may write.
    return commentable.try(:comments_allowed?, nil).present? if phase.blank?

    phase.feature?("resource.show_comments") && phase.permission_problem(nil) == :not_logged_in
  end

  # Back to the comment somebody wanted to answer, once they are signed in.
  def comment_sheet_return_path(comment)
    CGI.escape("#{commentable_path(comment).split("#").first}##{dom_id(comment)}")
  end

  def comment_sheet_date(comment)
    "#{l(comment.created_at, format: :date_only)}, #{l(comment.created_at, format: "%H:%M")}"
  end

  # A Kurzumfrage calls its comments "Antworten": the line to write and the empty sheet too.
  def comment_sheet_leave_text(commentable)
    return t("custom.projekts.projekt_questions.comments_placeholder") if commentable.is_a?(ProjektQuestion)

    leave_comment_text(commentable)
  end

  def comment_sheet_empty_text(commentable)
    return t("custom.projekts.projekt_questions.comments_empty") if commentable.is_a?(ProjektQuestion)

    t("custom.shared.comment_sheet.empty")
  end

  def comment_sheet_submit_text(parent_id, commentable = nil)
    return t("custom.shared.comment_sheet.submit_reply") if parent_id.present?
    return t("custom.projekts.projekt_questions.comments_button") if commentable.is_a?(ProjektQuestion)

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
    commentable_page_path(comment.commentable)
  end

  # The page an entry and its comments stand on.
  def commentable_page_path(commentable)
    return page_path(commentable.projekt.page.slug, projekt_phase_id: commentable.projekt_phase.id, anchor: "filter-subnav") if commentable.is_a?(ProjektQuestion)
    return page_path(commentable.projekt.page.slug, projekt_phase_id: commentable.id, anchor: "filter-subnav") if commentable.is_a?(ProjektPhase)
    # The comments below the list of projects hang on a project nobody can open.
    return projekts_path(anchor: "comments") if commentable.is_a?(Projekt) && commentable.special?
    # A commented passage: the text on its project page, the passage opened.
    return dt_legislation_passage_path(commentable) if commentable.is_a?(Legislation::Annotation)

    polymorphic_path(commentable)
  end

  # TODO provide correct return
  def commentable_url(comment)
    if comment.commentable.class.name == "ProjektQuestion"
      return root_url + "/#{comment.commentable.projekt.page.slug}?projekt_phase_id=#{comment.commentable.projekt.question_phase.id}#filter-subnav"
    end

    polymorphic_url(comment.commentable)
  end
end
