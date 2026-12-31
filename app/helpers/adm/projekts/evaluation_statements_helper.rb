module Adm::Projekts::EvaluationStatementsHelper
  EVALUATION_STATEMENT_KIND_STYLES = {
    "problem" => :danger,
    "solution" => :success,
    "concern" => :warning,
    "information" => :info
  }.freeze

  EVALUATION_STATEMENT_STATE_STYLES = { failed: :danger, edited: :warning, unread: :info }.freeze

  # From the contributions to the projekt page, in this order.
  EVALUATION_STATEMENTS_STEPS = %w[find check approve show].freeze

  # Characters shown before and after a passage.
  EVALUATION_STATEMENT_CONTEXT = 120

  # The text with the passage of every statement marked and numbered in the
  # order of the list. Statements may share a passage or overlap, so the text is
  # cut wherever one starts or ends, and a piece carries all of its numbers.
  def evaluation_statements_text(text, statements)
    cuts = [0, text.length, *statements.flat_map { [it.start_pos, it.end_pos] }].uniq.sort

    safe_join(cuts.each_cons(2).map do |from, to|
      piece = text[from...to]
      numbers = (1..statements.size).select do |number|
        statements[number - 1].start_pos <= from && statements[number - 1].end_pos >= to
      end

      piece.blank? || numbers.empty? ? piece : evaluation_statement_mark(piece, numbers)
    end)
  end

  # The passage of one statement with a few words around it.
  def evaluation_statement_excerpt(passage)
    before, after = passage.context(EVALUATION_STATEMENT_CONTEXT)

    safe_join([before, evaluation_statement_passage_mark(passage.quote), after])
  end

  def evaluation_statements_contribution_path(contribution)
    return comment_path(contribution) if contribution.is_a?(::Comment)

    similar_contributions_backend_path_for(contribution)
  end

  def evaluation_statement_kind_badge(statement)
    kern_badge(t("adm.projekts.evaluation_statements.kinds.#{statement.kind}"),
               style: EVALUATION_STATEMENT_KIND_STYLES.fetch(statement.kind), size: :small)
  end

  # Nil for a contribution that has been read, which is the normal case.
  def evaluation_statements_state_badge(state)
    style = EVALUATION_STATEMENT_STATE_STYLES[state]

    kern_badge(t("adm.projekts.evaluation_statements.states.#{state}"), style: style, size: :small) if style
  end

  def evaluation_theme_status_badge(theme)
    key = theme.approved? ? "approved" : "draft"

    kern_badge(t("adm.projekts.evaluation_statements.theme_status.#{key}"),
               style: theme.approved? ? :success : :info, size: :small)
  end

  def evaluation_theme_figures(entry)
    t("adm.projekts.evaluation_statements.theme_figures",
      statements: t("adm.projekts.evaluation_statements.figures.statements", count: entry.statements_count),
      people: t("adm.projekts.evaluation_statements.figures.people", count: entry.people_count))
  end

  # The account of whoever approved it may be gone by now.
  def evaluation_theme_approval(theme)
    date = l(theme.approved_at.to_date, format: :date_only)
    name = theme.approved_by&.name.presence

    t("adm.projekts.evaluation_statements.approved_#{name ? "by" : "on"}", date: date, name: name)
  end

  # Whether visitors see what is approved in the phase.
  def evaluation_themes_shown?(projekt_phase)
    projekt_phase.projekt_phase_evaluation_visibility&.show_themes || false
  end

  # What visitors see where the themes stand on the projekt page.
  def evaluation_themes_public_state(projekt_phase)
    return "shown" if evaluation_themes_shown?(projekt_phase)

    choice = projekt_phase.projekt_phase_evaluation_visibility&.themes_choice
    data = projekt_phase.projekt_phase_evaluation&.data

    choice == "automatic" && data.present? && phase_has_automatic_themes?(data) ? "automatic" : "hidden"
  end

  # What is behind somebody. No overview means that a run is going on, so the
  # themes are about to change and everything starts with it again.
  def evaluation_statements_done_steps(projekt_phase, overview, finished:)
    return [] unless overview && finished

    approved = overview.approved_themes.any?
    drafts = overview.themes.any? { !it.theme.approved? && it.statements_count.positive? }

    EVALUATION_STATEMENTS_STEPS.zip([
      true, approved, approved && !drafts, approved && evaluation_themes_shown?(projekt_phase)
    ]).filter_map { |step, done| step if done }
  end

  # Whether visitors read the passage of the statement right now.
  def evaluation_statement_public?(projekt_phase, statement)
    approved_at = statement.evaluation_theme&.approved_at
    return false if approved_at.nil? || statement.dismissed_at || !evaluation_themes_shown?(projekt_phase)

    statement.assigned_at.present? && statement.assigned_at <= approved_at
  end

  def evaluation_themes_approve_all_question(projekt_phase, count)
    scope = "adm.projekts.evaluation_statements.themes"

    [t("#{scope}.approve_all_confirm", count: count),
     (t("#{scope}.approve_all_public") if evaluation_themes_shown?(projekt_phase))].compact.join(" ")
  end

  # Whether visitors can read the answer, and if not, what is missing.
  def evaluation_theme_response_state(theme, projekt_phase)
    key = if !theme.response_published_at then "unpublished"
          elsif !theme.approved? then "not_approved"
          elsif !evaluation_themes_shown?(projekt_phase) then "themes_hidden"
          else "public"
          end

    t("adm.projekts.evaluation_themes.response.states.#{key}")
  end

  def evaluation_statements_tabs(projekt_phase, overview, current)
    figures = overview.figures
    counts = { "themes" => overview.themes.size, "unassigned" => figures.unassigned,
               "dismissed" => figures.dismissed, "contributions" => overview.total }

    counts.map do |view, count|
      { label: "#{t("adm.projekts.evaluation_statements.views.#{view}")} (#{count})",
        url: adm_projekts_phase_evaluation_statements_path(projekt_phase, view: view),
        current: view == current }
    end
  end

  # Names what is lost, so nobody throws away their own work by accident.
  def evaluation_statements_restart_question(overview, projekt_phase)
    scope = "adm.projekts.evaluation_statements"
    losses = overview.losses.reject { |_key, count| count.zero? }
                     .map { |key, count| t("#{scope}.losses.#{key}", count: count) }

    [t("#{scope}.show.restart_confirm", count: overview.total),
     (t("#{scope}.losses.text", list: losses.join(", ")) if losses.any?),
     (t("#{scope}.losses.public") if projekt_phase.public_evaluation_themes?)].compact.join(" ")
  end

  # What can be done with the chosen statements of a theme or of a list.
  def evaluation_statement_targets(themes, unassigned: false)
    scope = "adm.projekts.evaluation_statements.move"
    others = [([t("#{scope}.none"), "none"] unless unassigned), [t("#{scope}.dismiss"), "dismiss"]].compact

    grouped_options_for_select({ t("#{scope}.to_theme") => themes.map { [it.title, it.id] },
                                 t("#{scope}.others") => others }.reject { |_group, options| options.empty? })
  end

  private

    def evaluation_statement_mark(piece, numbers)
      list = numbers.join(", ")

      tag.mark(class: "adm-statement-mark") do
        safe_join([
          piece,
          tag.sup(list, class: "adm-statement-mark__number", aria: { hidden: true }),
          tag.span(" (#{t("adm.projekts.evaluation_statements.mark", count: numbers.size, numbers: list)})",
                   class: "kern-sr-only")
        ])
      end
    end

    def evaluation_statement_passage_mark(quote)
      tag.mark(class: "adm-statement-mark") do
        safe_join([quote, tag.span(" (#{t("adm.projekts.evaluation_statements.passage_mark")})",
                                   class: "kern-sr-only")])
      end
    end
end
