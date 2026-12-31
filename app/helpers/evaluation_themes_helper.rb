# The approved themes of a phase as visitors read them on the projekt page.
module EvaluationThemesHelper
  EVALUATION_THEME_PASSAGES_SHOWN = 3

  # Characters shown before and after a passage.
  EVALUATION_THEME_CONTEXT = 120

  EVALUATION_THEME_FIGURE_ICONS = {
    contributions: "fa-lightbulb",
    statements: "fa-comment-dots",
    themes: "fa-layer-group"
  }.freeze

  # Nil when there is nothing to show to this viewer, or when the projekt page
  # shows the automatic themes. Whoever may edit the projekt sees the approved
  # ones before they are public, because the switch is there.
  def footer_evaluation_themes(projekt_phase)
    return unless projekt_phase.shown_themes_section == "themes"

    shown = projekt_phase.projekt_phase_evaluation_visibility&.show_themes
    return unless shown || can?(:edit, projekt_phase.projekt)

    ::EvaluationStatements::PublicThemes.new(projekt_phase).then { it if it.any? }
  end

  def public_evaluation_theme_figures(theme)
    t("custom.evaluation_themes.theme_figures",
      statements: t("custom.evaluation_themes.counted.statements", count: theme.statements_count),
      people: t("custom.evaluation_themes.counted.people", count: theme.people_count))
  end

  # The passage with a few words around it.
  def public_evaluation_passage_excerpt(passage)
    before, after = passage.context(EVALUATION_THEME_CONTEXT)
    mark = tag.mark(class: "evaluation-theme__mark") do
      safe_join([passage.quote, tag.span(" (#{t("custom.evaluation_themes.mark")})", class: "show-for-sr")])
    end

    safe_join([before, mark, after])
  end

  # A comment has no title, so its link says when it was written.
  def public_evaluation_passage_label(passage)
    return passage.title if passage.title.present?

    written_on = passage.contribution.created_at.to_date
    t("custom.evaluation_themes.comment", date: l(written_on, format: :date_only))
  end

  def public_evaluation_passage_path(passage)
    contribution = passage.contribution

    case contribution
    when ::Comment then comment_path(contribution)
    when ::Budget::Investment then budget_investment_path(contribution.budget_id, contribution)
    else proposal_path(contribution)
    end
  end
end
