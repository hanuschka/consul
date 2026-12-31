module Adm::Projekts::EvaluationHelper
  MAX_OUTDATED_THEMES = 5

  CHART_PALETTE = %w[
    #1E40AF #059669 #D97706 #7C3AED
    #DB2777 #0891B2 #DC2626 #65A30D
  ].freeze

  EVALUATION_AI_SECTIONS = %w[
    phase_summary
    tone
    label_sentiment
    ai_summary
    key_findings
    topic_clustering
    semantic_clustering
    ai_questions
    open_answer_themes
    themes
  ].freeze

  MITMACHBOX_PHASE_TYPE = "ProjektPhase::MitmachboxPhase".freeze

  # The phase types whose figures count as contributions resp. supports in the
  # totals of ProjektEvaluations::AggregateStatistics.
  CONTRIBUTION_PHASE_TYPES = %w[
    ProjektPhase::ProposalPhase ProjektPhase::BudgetPhase ProjektPhase::CommentPhase ProjektPhase::VotingPhase
  ].freeze
  SUPPORT_PHASE_TYPES = %w[ProjektPhase::ProposalPhase ProjektPhase::BudgetPhase].freeze

  def evaluation_ai_section_keys
    EVALUATION_AI_SECTIONS
  end

  # The name of an evaluation section on the visibility page, in the PDF
  # options and at the switches of the footer. A Mitmachbox phase uses the
  # headings of its own blocks; its AI sections and the other phase types keep
  # the shared names.
  def evaluation_section_label(section_key, phase_type = nil)
    evaluation_section_text(section_key, phase_type, "titles", "sections", section_key.to_s.humanize)
  end

  # The sentence under that name; for a Mitmachbox phase the one under the heading of its block.
  def evaluation_section_description(section_key, phase_type = nil)
    evaluation_section_text(section_key, phase_type, "hints", "section_descriptions", "")
  end

  def evaluation_section_text(section_key, phase_type, mitmachbox_kind, kind, fallback)
    shared = :"adm.projekts.projekts.evaluation.pdf_options.#{kind}.#{section_key}"
    return t(shared, default: fallback) unless phase_type.to_s == MITMACHBOX_PHASE_TYPE

    own = :"adm.projekts.projekts.evaluation.mitmachbox.#{mitmachbox_kind}.#{section_key}"
    t(own, default: [shared, fallback])
  end

  # The figures in the head of the PDF, as { value:, label: }. The participants
  # (in a project of Mitmachbox phases only they are its answers, so named),
  # then contributions and supports where a phase of the project brings them
  # or they are not zero.
  def evaluation_report_header_metrics(totals, phase_types)
    scope = "adm.projekts.projekts.evaluation"
    only_mitmachbox = phase_types.any? && phase_types.all?(MITMACHBOX_PHASE_TYPE)
    contributions = totals["total_contributions"].to_i
    supports = totals["total_supports"].to_i

    metrics = [{ value: totals["total_participants"].to_i,
                 label: t("#{scope}.#{only_mitmachbox ? "mitmachbox_responses" : "participants"}") }]
    if contributions.positive? || phase_types.intersect?(CONTRIBUTION_PHASE_TYPES)
      metrics << { value: contributions, label: t("#{scope}.contributions") }
    end
    if supports.positive? || phase_types.intersect?(SUPPORT_PHASE_TYPES)
      metrics << { value: supports, label: t("#{scope}.supports") }
    end
    metrics
  end

  def evaluation_section_tabs(section_key)
    key = section_key.to_s

    if EVALUATION_AI_SECTIONS.include?(key)
      "ai"
    else
      "stats"
    end
  end

  def evaluation_section_has_data?(phase, section_key)
    ::ProjektEvaluations::SectionDataPresence.has_data?(phase, section_key)
  end

  def evaluation_visibility_subgroups(available_sections)
    ai_sections = available_sections & EVALUATION_AI_SECTIONS
    # Themes that were approved need no AI any more. Without their switch, saving
    # the page would turn them off.
    ai_sections &= [PdfServices::EvaluationPdfSelection::THEMES_SECTION] if !Ai::Settings.ai_available?
    # The row of the themes offers both versions (see #evaluation_themes_choice?).
    ai_sections -= ["topic_clustering"] if ai_sections.include?("themes")

    [
      {
        key: "stats",
        icon: "monitoring",
        label_key: "adm.projekts.projekts.evaluation.view_tabs.stats",
        sections: available_sections - EVALUATION_AI_SECTIONS
      },
      {
        key: "ai",
        icon: "auto_awesome",
        label_key: "adm.projekts.projekts.evaluation.view_tabs.ai",
        sections: ai_sections
      }
    ]
  end

  # Whether visitors of the phase can get either version of the themes. A comment
  # phase has no automatic ones, so its approved themes have a plain switch.
  def evaluation_themes_choice?(projekt_phase)
    available = ::PdfServices::EvaluationPdfSelection.available_sections(projekt_phase.type)

    available.include?("topic_clustering") && ::EvaluationStatements.enabled_for?(projekt_phase)
  end

  # Whether visitors get the automatic themes although somebody approved others.
  def automatic_themes_outdated?(projekt_phase)
    data = projekt_phase.projekt_phase_evaluation&.data

    return false unless data.present? && phase_has_automatic_themes?(data)

    ::EvaluationStatements.approved_themes?(projekt_phase)
  end

  def evaluation_chart_colors(values, base_colors = nil)
    source = base_colors.presence || CHART_PALETTE

    values.each_index.map { |index| source[index % source.size] }
  end

  def evaluation_phase_palette
    palette = {
      "ProjektPhase::ProposalPhase" => {
        accent: "#059669",
        accent_light: "#D1FAE5",
        shades: ["#059669", "#10B981", "#34D399", "#6EE7B7", "#A7F3D0", "#D1FAE5"]
      },
      "ProjektPhase::VotingPhase" => {
        accent: "#1E40AF",
        accent_light: "#DBEAFE",
        shades: ["#1E40AF", "#1E3A8A", "#3B82F6", "#60A5FA", "#93C5FD", "#DBEAFE"]
      },
      "ProjektPhase::BudgetPhase" => {
        accent: "#D97706",
        accent_light: "#FEF3C7",
        shades: ["#D97706", "#F59E0B", "#FBBF24", "#FCD34D", "#FDE68A", "#FEF3C7"]
      },
      "ProjektPhase::CommentPhase" => {
        accent: "#7C3AED",
        accent_light: "#EDE9FE",
        shades: ["#7C3AED", "#8B5CF6", "#A78BFA", "#C4B5FD", "#DDD6FE", "#EDE9FE"]
      },
      "ProjektPhase::MitmachboxPhase" => {
        accent: "#0E7490",
        accent_light: "#CFFAFE",
        shades: ["#0E7490", "#0891B2", "#06B6D4", "#22D3EE", "#67E8F9", "#CFFAFE"]
      }
    }
    palette.default = palette["ProjektPhase::ProposalPhase"]

    palette
  end

  # The admin view of a single phase uses the backend blue (the KERN action colour) instead of the phase colour;
  # the project page, the PDF and the overview of all phases keep the phase colours.
  def evaluation_backend_palette
    {
      accent: "#1A3CA3",
      accent_light: "#E4E8F4",
      shades: ["#1A3CA3", "#3D5BC0", "#6580D2", "#8FA3E0", "#B9C6EC", "#E4E8F4"]
    }
  end

  def evaluation_phase_kpi_config
    ::ProjektEvaluations::AggregateStatistics::PHASE_KPI_CONFIG
  end

  def evaluation_phase_section_partial
    {
      "ProjektPhase::ProposalPhase" => "proposal_phase_section",
      "ProjektPhase::VotingPhase" => "voting_phase_section",
      "ProjektPhase::BudgetPhase" => "budget_phase_section",
      "ProjektPhase::CommentPhase" => "comment_phase_section",
      "ProjektPhase::MitmachboxPhase" => "mitmachbox_phase_section"
    }
  end

  def phase_summary_sections(short_summary)
    case short_summary
    when Array
      short_summary.filter_map do |section|
        next if !section.is_a?(Hash)

        body = (section["body"] || section[:body]).to_s.strip
        next if body.blank?

        heading = (section["heading"] || section[:heading]).to_s.strip
        entry = { "heading" => heading.presence, "body" => body }
        # Set by the number check of the Mitmachbox AI summary: a figure it could not back.
        entry["unverified"] = true if (section["unverified"] || section[:unverified]) == true

        entry
      end
    when String
      text = short_summary.strip
      text.present? ? [{ "heading" => nil, "body" => text }] : []
    else
      []
    end
  end

  def phase_summary_plain_text(short_summary)
    sections = phase_summary_sections(short_summary)
    return nil if sections.empty?

    sections.map { |section| section["body"] }.join(" ")
  end

  def evaluation_plain_text(html_or_text)
    return "" if html_or_text.blank?

    with_spaces = html_or_text.to_s.gsub(%r{</(?:h3|p)>}i, " ")

    strip_tags(with_spaces).squish
  end

  # What the admin should know about the last AI analysis of a phase: that it
  # failed as a whole or in part, that long texts were shortened for it, or that
  # its key findings rest on themes that are not approved any more.
  # Each notice has a title and its paragraphs.
  def evaluation_ai_notices(phase, projekt_phase)
    scope = "adm.projekts.projekts.evaluation.ai_notices"
    notes = (phase["ai_stats"] || {})["analysis_notes"] || {}
    shortened = %w[shortened shortened_comments].filter_map do |key|
      next if notes[key].blank?

      t("#{scope}.#{key}_text", count: notes[key]["count"], limit: notes[key]["limit"])
    end

    notices = []

    if projekt_phase.ai_stats_refresh_failed?
      notices << { title: t("#{scope}.refresh_failed_title"),
                   paragraphs: [t("#{scope}.refresh_failed_text")] }
    elsif (failed = shown_failed_groupings(notes, projekt_phase)).any?
      sections = failed.map { t("custom.ai_stats.#{it}.title") }.to_sentence
      notices << { title: t("#{scope}.clustering_failed_title"),
                   paragraphs: [t("#{scope}.clustering_failed_text", sections: sections)] }
    end

    notices << { title: t("#{scope}.shortened_title"), paragraphs: shortened } if shortened.any?

    if (outdated = projekt_phase.projekt_phase_evaluation&.outdated_key_findings_themes).present?
      text = t("#{scope}.outdated_findings_text", themes: outdated_theme_names(outdated))
      notices << { title: t("#{scope}.outdated_findings_title"), paragraphs: [text] }
    end

    notices
  end

  def outdated_theme_names(themes)
    scope = "adm.projekts.projekts.evaluation.ai_notices"
    names = themes.first(MAX_OUTDATED_THEMES).map { t("#{scope}.theme_name", title: it["title"]) }
    more = themes.size - names.size

    [*names, (t("#{scope}.more_themes", count: more) if more.positive?)].compact
      .to_sentence(last_word_connector: t("support.array.two_words_connector"))
  end

  # The evaluation of a comment phase does not show the groupings, and approved
  # themes take the place of the automatic ones.
  def shown_failed_groupings(notes, projekt_phase)
    return [] if projekt_phase.is_a?(ProjektPhase::CommentPhase)

    failed = Array(notes["failed"]) & %w[topic_clustering semantic_clustering]
    failed -= ["topic_clustering"] if ::EvaluationStatements.approved_themes?(projekt_phase)
    failed
  end

  # Whether the analysis formed themes by itself that this type of phase shows.
  def phase_has_automatic_themes?(phase)
    available = ::PdfServices::EvaluationPdfSelection.available_sections(phase["phase_type"])

    available.include?("topic_clustering") && evaluation_section_has_data?(phase, "topic_clustering")
  end

  def phase_has_ai_content?(phase)
    ai_stats = phase["ai_stats"] || {}

    ai_stats["summary"].present? ||
      ai_stats["topic_clustering"].present? ||
      ai_stats["semantic_clustering"].present? ||
      phase["key_findings"].present? ||
      phase["evaluation_summary"].present?
  end
end
