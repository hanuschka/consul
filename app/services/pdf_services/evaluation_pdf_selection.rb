class PdfServices::EvaluationPdfSelection
  PHASE_SECTIONS = {
    "ProjektPhase::ProposalPhase" => %w[kpis key_metrics phase_summary tone ranking ai_summary timeline label_sentiment user_segments heatmap key_findings topic_clustering semantic_clustering ai_questions],
    "ProjektPhase::VotingPhase" => %w[kpis questions open_responses ai_summary key_findings ai_questions],
    "ProjektPhase::BudgetPhase" => %w[kpis phase_summary tone timeline label_sentiment user_segments budget_segments heatmap key_findings topic_clustering semantic_clustering ai_questions],
    "ProjektPhase::CommentPhase" => %w[kpis phase_summary tone timeline user_segments key_findings ai_questions],
    "ProjektPhase::MitmachboxPhase" => %w[kpis timeline channels hours languages questions rounds crosstabs open_responses]
  }.freeze

  # Offered for a Mitmachbox phase only where AI is available (see .available_sections).
  MITMACHBOX_AI_SECTIONS = %w[key_findings ai_questions open_answer_themes].freeze

  # Of those, the ones that need the phase's switch for the AI analysis of free
  # texts (ProjektPhase::MitmachboxPhase#ai_open_answers?) on top of AI.
  MITMACHBOX_OPEN_ANSWER_SECTIONS = %w[open_answer_themes].freeze

  PDF_EXCLUDED_SECTIONS = %w[heatmap].freeze

  # Never shown publicly (the footer leaves them out), so without a switch on
  # the visibility page; the PDF still offers them.
  PUBLIC_EXCLUDED_SECTIONS = %w[open_answer_themes].freeze

  # The approved themes of the statements (EvaluationStatements). They have a
  # switch of their own and do not come from the stored evaluation, so they are
  # not among the available sections: the switch of a whole tab leaves them off.
  THEMES_SECTION = "themes".freeze

  # The version of the themes the analysis forms by itself. A report shows it
  # only as long as no theme is approved.
  AUTOMATIC_THEMES_SECTION = "topic_clustering".freeze

  ALL_SECTIONS = [*PHASE_SECTIONS.values.flatten, *MITMACHBOX_AI_SECTIONS, THEMES_SECTION].uniq.freeze

  attr_reader :phase_ids, :sections_by_phase, :include_report

  def self.all(evaluation)
    phases = evaluation.phases_data
    phase_ids = phases.map { |p| p["phase_id"].to_i }
    records = phase_records(phase_ids)
    sections_by_phase = phases.each_with_object({}) do |phase, hash|
      id = phase["phase_id"].to_i
      hash[id] = sections_with_themes(phase["phase_type"], records[id])
    end

    new(phase_ids: phase_ids, sections_by_phase: sections_by_phase, include_report: true)
  end

  def self.from_saved_visibilities(evaluation)
    phases = evaluation.phases_data
    phase_ids = phases.map { |p| p["phase_id"].to_i }
    visibilities = visibilities_by_phase_id(phase_ids)
    records = phase_records(phase_ids)
    sections_by_phase = phases.each_with_object({}) do |phase, hash|
      available = available_sections(phase["phase_type"], phase: records[phase["phase_id"].to_i])
      hash[phase["phase_id"].to_i] = visible_section_keys_for(phase["phase_id"], available, visibilities)
    end

    new(phase_ids: phase_ids, sections_by_phase: sections_by_phase, include_report: true)
  end

  def self.visibilities_by_phase_id(phase_ids)
    ProjektPhaseEvaluationVisibility
      .where(projekt_phase_id: phase_ids)
      .index_by(&:projekt_phase_id)
  end

  # The phases by id, to ask each Mitmachbox phase for its switches (see
  # .available_sections). One query for the whole evaluation.
  def self.phase_records(phase_ids)
    records = ProjektPhase.where(id: phase_ids)
    records = records.includes(:settings) if ::Ai::Settings.ai_available?
    records.index_by(&:id)
  end

  def self.defaults_for(evaluation:, phase_id:, section_group: nil)
    return all(evaluation) if phase_id.blank?

    phase = evaluation.phases_data.find { |p| p["phase_id"].to_i == phase_id.to_i }
    return all(evaluation) if phase.nil?

    available = sections_with_themes(phase["phase_type"], ProjektPhase.find_by(id: phase_id))
    visible = visible_section_keys_for(phase_id, available)
    scoped = filter_by_section_group(visible, section_group)

    new(
      phase_ids: [phase_id.to_i],
      sections_by_phase: { phase_id.to_i => scoped },
      include_report: false
    )
  end

  def self.filter_by_section_group(section_keys, section_group)
    ai_keys = Adm::Projekts::EvaluationHelper::EVALUATION_AI_SECTIONS

    case section_group.to_s
    when "stats"
      section_keys - ai_keys
    when "ai"
      section_keys & ai_keys
    else
      section_keys
    end
  end

  def self.visible_section_keys_for(phase_id, available_keys, visibilities = nil)
    visibility =
      if visibilities
        visibilities[phase_id.to_i]
      else
        ProjektPhaseEvaluationVisibility.find_by(projekt_phase_id: phase_id)
      end

    return available_keys if visibility.nil?

    visible = visibility.visible_sections
    themes = [THEMES_SECTION, AUTOMATIC_THEMES_SECTION]
    # A report has one section for the themes, whichever version visitors see.
    visible |= themes if visible.intersect?(themes)

    available_keys & visible
  end

  def self.from_params(evaluation, raw_params)
    return all(evaluation) if raw_params.blank?

    params_hash = raw_params.respond_to?(:to_unsafe_h) ? raw_params.to_unsafe_h : raw_params.to_h
    params_hash = params_hash.with_indifferent_access

    phase_ids = Array(params_hash[:phase_ids]).map(&:to_i)
    raw_sections = params_hash[:sections] || {}

    records = ProjektPhase.where(id: raw_sections.keys).index_by(&:id)
    sections_by_phase = raw_sections.each_with_object({}) do |(phase_id_key, section_list), hash|
      phase_id = phase_id_key.to_i
      hash[phase_id] = with_current_themes(Array(section_list).map(&:to_s) & ALL_SECTIONS, records[phase_id])
    end

    include_report = ActiveModel::Type::Boolean.new.cast(params_hash[:include_report])

    new(
      phase_ids: phase_ids,
      sections_by_phase: sections_by_phase,
      include_report: include_report
    )
  end

  # The sections a phase can show. The themes of the free texts of a Mitmachbox
  # phase need its switch on, so they are offered only for a given phase
  # (record) that has it on; asked by type alone they stay out.
  def self.available_sections(phase_type, phase: nil)
    sections = PHASE_SECTIONS[phase_type] || []
    return sections if phase_type != "ProjektPhase::MitmachboxPhase" || !::Ai::Settings.ai_available?

    ai_sections = MITMACHBOX_AI_SECTIONS
    ai_sections -= MITMACHBOX_OPEN_ANSWER_SECTIONS if !phase.respond_to?(:ai_open_answers?) || !phase.ai_open_answers?

    sections + ai_sections
  end

  # The sections the visibility page offers a switch for. The AI sections of a
  # Mitmachbox phase never show publicly (KI Part 1, decision 9): no switch.
  def self.visibility_sections(phase_type, phase: nil)
    sections = available_sections(phase_type, phase: phase) - PUBLIC_EXCLUDED_SECTIONS
    return sections - MITMACHBOX_AI_SECTIONS if phase_type == "ProjektPhase::MitmachboxPhase"
    # Offered with and without themes: a save of the page takes a missing switch for off.
    return sections unless phase && ::EvaluationStatements.enabled_for?(phase)

    with_themes(sections)
  end

  def self.pdf_available_sections(phase_type, phase: nil)
    sections_with_themes(phase_type, phase) - PDF_EXCLUDED_SECTIONS
  end

  def self.sections_with_themes(phase_type, phase)
    sections = available_sections(phase_type, phase: phase)
    return sections unless phase && ::EvaluationStatements.approved_themes?(phase)

    with_themes(sections) - [AUTOMATIC_THEMES_SECTION]
  end
  private_class_method :sections_with_themes

  def self.with_themes(sections)
    sections.dup.insert(sections.index("key_findings") + 1, THEMES_SECTION)
  end
  private_class_method :with_themes

  # A theme may have been approved, or lost its approval, since the form was opened.
  def self.with_current_themes(sections, phase)
    themes = [THEMES_SECTION, AUTOMATIC_THEMES_SECTION]
    return sections unless phase && sections.intersect?(themes)

    approved = ::EvaluationStatements.approved_themes?(phase)
    (sections - themes) << (approved ? THEMES_SECTION : AUTOMATIC_THEMES_SECTION)
  end
  private_class_method :with_current_themes

  def initialize(phase_ids:, sections_by_phase:, include_report: true)
    @phase_ids = phase_ids
    @sections_by_phase = sections_by_phase
    @include_report = include_report
  end

  def include_phase?(phase_id)
    phase_ids.include?(phase_id.to_i)
  end

  def include_section?(phase_id, section)
    return false unless include_phase?(phase_id)

    (sections_by_phase[phase_id.to_i] || []).include?(section.to_s)
  end

  def include_report?
    @include_report
  end
end
