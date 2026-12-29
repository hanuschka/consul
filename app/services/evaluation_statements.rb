# Finds the single statements in the contributions of a phase and marks them in
# the original text.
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

  # The contributions that count: published, accepted and not hidden.
  def self.contributions(projekt_phase)
    AiAnalytics::ClusteringCore.resources_scope(projekt_phase).includes(:translations)
  end

  # The sources of what counts in the phase right now. A contribution that was
  # withdrawn after it had been read keeps its source, but is not in here.
  def self.current_sources(projekt_phase)
    contributions = AiAnalytics::ClusteringCore.resources_scope(projekt_phase)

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
end
