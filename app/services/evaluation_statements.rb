# Finds the single statements in the contributions of a phase, marks them in the
# original text and groups them into themes.
module EvaluationStatements
  SETTING_KEY = "ai.evaluation_statements".freeze

  PHASE_TYPES = %w[
    ProjektPhase::ProposalPhase
    ProjektPhase::BudgetPhase
    ProjektPhase::CommentPhase
  ].freeze

  # Whether the instance wants the evaluation at all; off by default.
  def self.enabled?
    ::Ai::Settings.feature_enabled? && Setting[SETTING_KEY].present?
  end

  # Whether a run can be started now.
  def self.available?
    enabled? && ::Ai::Settings.ai_available?
  end

  def self.enabled_for?(projekt_phase)
    PHASE_TYPES.include?(projekt_phase.type) && enabled?
  end

  # Whether reports may use the themes of the phase.
  def self.approved_themes?(projekt_phase)
    enabled_for?(projekt_phase) && EvaluationStatement.kept.exists?(
      evaluation_theme: projekt_phase.evaluation_themes.approved, evaluation_source: current_sources(projekt_phase)
    )
  end

  # The contributions that count: published, accepted and not hidden.
  def self.contributions(projekt_phase)
    AiAnalytics::ClusteringCore.resources_scope(projekt_phase).includes(:translations)
  end

  # The sources of what counts in the phase right now. A contribution that was
  # withdrawn after it had been read keeps its source, but is not in here.
  def self.current_sources(projekt_phase)
    sources_in(AiAnalytics::ClusteringCore.resources_scope(projekt_phase))
  end

  # The same for a part of the contributions, given as a relation.
  def self.sources_in(contributions)
    EvaluationSource.where(
      source_type: contributions.klass.polymorphic_name,
      source_id: contributions.reorder(nil).select(:id),
      field_key: ""
    )
  end

  # One contribution has one source, whichever phase it was in before.
  def self.sources_of(contributions)
    return EvaluationSource.none if contributions.empty?

    EvaluationSource.where(
      source_type: contributions.first.class.polymorphic_name,
      source_id: contributions.map(&:id),
      field_key: ""
    )
  end

  # Who wrote it. Staff enter contributions for several people under one account.
  def self.person_of(contribution)
    return contribution.user_id if contribution.is_a?(::Comment)

    [contribution.author_id, contribution.on_behalf_of.to_s.squish.downcase]
  end

  # What was written in the contributions of the given statements.
  def self.texts_of(projekt_phase, statements)
    sources = EvaluationSource.where(id: statements.reorder(nil).select(:evaluation_source_id))

    contributions(projekt_phase).where(id: sources.select(:source_id)).map do |contribution|
      text = EvaluationStatements::ContributionText.new(contribution)
      "#{text.title}\n#{text.text}"
    end
  end
end
