class ProjektEvaluations::GeneratePhaseEvaluation < ApplicationService
  AI_DATA_KEYS = %i[
    ai_stats ai_stats_refreshed_at evaluation_summary
    short_summary key_findings key_findings_themes ai_generated_at open_answer_themes
  ].freeze

  def initialize(projekt_phase_evaluation)
    @row = projekt_phase_evaluation
    @projekt_phase = projekt_phase_evaluation.projekt_phase
  end

  def self.regenerate_regular_stats(projekt_phase_evaluation)
    new(projekt_phase_evaluation).regenerate_regular_stats
  end

  def self.refresh_regular_stats(projekt_phase_evaluation)
    new(projekt_phase_evaluation).refresh_regular_stats
  end

  def self.regenerate_ai_stats(projekt_phase_evaluation)
    new(projekt_phase_evaluation).regenerate_ai_stats
  end

  def call
    refresh_precomputed_phase_stats

    run do |base|
      next {} if base.blank?

      build_regular_data(base).merge(ai_data(base))
    end
  end

  def regenerate_regular_stats
    refresh_precomputed_phase_stats

    run do |base|
      next existing_data if base.blank?

      existing_data.merge(build_regular_data(base))
    end
  end

  def refresh_regular_stats
    return if !supported_phase_type?

    refresh_precomputed_phase_stats
    base = aggregate_phase_stats
    return if base.blank?

    @row.update!(
      status: :completed,
      generated_at: Time.current,
      data: existing_data.merge(build_regular_data(base)).deep_stringify_keys
    )

    @row
  rescue StandardError => e
    Rails.logger.error(
      "[Evaluation] Background regular-stats refresh failed for row ##{@row.id} (phase ##{@projekt_phase.id}): #{error_detail(e)}"
    )

    nil
  end

  def regenerate_ai_stats
    return regenerate_mitmachbox_ai_stats if mitmachbox_phase?

    run do |base|
      next existing_data if base.blank? || !Ai::Settings.ai_available?

      existing_data.merge(build_ai_data(base))
    end
  end

  private

  def run
    if !supported_phase_type?
      @row.destroy
      return nil
    end

    @row.update!(status: :processing)

    phase_data = yield(aggregate_phase_stats)

    @row.update!(
      status: :completed,
      generated_at: Time.current,
      data: phase_data.deep_stringify_keys
    )

    @row
  rescue StandardError => e
    @row.update(status: :failed)
    Rails.logger.error(
      "[Evaluation] Phase generation failed for row ##{@row.id} (phase ##{@projekt_phase.id}): #{error_detail(e)}"
    )

    raise
  end

  def build_regular_data(base)
    base.merge(
      full_stats: ProjektPhaseStats::FullStatsCollector.call(@projekt_phase),
      regular_generated_at: Time.current.iso8601
    )
  end

  def refresh_precomputed_phase_stats
    service_class = ProjektPhase::StatsRefreshService::STATS_SERVICES[@projekt_phase.class]
    return if service_class.blank?

    service_class.new(@projekt_phase).call
    @projekt_phase.reload
  rescue StandardError => e
    Rails.logger.warn(
      "[Evaluation] precomputed stats refresh failed for phase ##{@projekt_phase.id}: #{e.message}"
    )
  end

  # A Mitmachbox phase gets key findings and a short summary from its numbers
  # (and, with its switch on, themes and tone of its free texts), no ai_stats
  # and no evaluation_summary. Without AI every phase keeps the AI keys its row
  # already carries.
  def ai_data(base)
    return existing_data.slice(*AI_DATA_KEYS) if !Ai::Settings.ai_available?

    mitmachbox_phase? ? build_mitmachbox_ai_data(base[:stats]) : build_ai_data(base)
  end

  # The AI keys of a Mitmachbox phase, from the stats about to be stored (or
  # the stored ones). A call that fails or yields nothing (nil) keeps the
  # value the row had; ai_generated_at moves only when a call answered. An AI
  # failure never costs the stats.
  #
  # The themes of the free texts come first (texts -> themes -> tone); the key
  # is absent from the result when they are to be removed, so a caller merging
  # into the stored data takes it out first (see regenerate_mitmachbox_ai_stats).
  # Findings and summary get the value of this run (a kept previous one after a
  # platform error, nil when removed): only titles and counts reach them.
  def build_mitmachbox_ai_data(stats)
    previous = existing_data
    open_answers = build_open_answer_themes(stats, previous[:open_answer_themes])
    findings = Mitmachbox::EvaluationAiFindings.new(@projekt_phase, stats, themes: open_answers).call
    summary = Mitmachbox::EvaluationAiSummary.new(@projekt_phase, stats, themes: open_answers).call
    answered = !findings.nil? || !summary.nil?

    {
      key_findings: findings.nil? ? previous[:key_findings] : findings,
      short_summary: summary.nil? ? previous[:short_summary] : summary,
      open_answer_themes: open_answers,
      ai_generated_at: answered ? Time.current.iso8601 : previous[:ai_generated_at]
    }.compact
  end

  # The stored themes and tone of the phase's free texts: nil removes them.
  #
  # - Without AI the stored value stays untouched and nothing is called.
  # - With AI and the switch off the value goes (nil), nothing is called.
  # - With the switch on the texts are read live from the platform and passed
  #   on as local variables: they are not kept. A platform error or a themes
  #   call that failed as a whole keeps the previous value; only the error
  #   class is logged, a message can echo what the platform answered.
  # - A phase without an open question has no themes (nil).
  def build_open_answer_themes(stats, previous)
    return previous if !Ai::Settings.ai_available?
    return if !@projekt_phase.ai_open_answers?

    questions = Mitmachbox::OpenAnswerTexts.new(@projekt_phase, stats).call
    return if questions.empty?

    themes = Mitmachbox::OpenAnswerThemes.new(@projekt_phase, questions).call
    return previous if themes.nil?

    {
      generated_at: Time.current.iso8601,
      tone: Mitmachbox::OpenAnswerTone.new(@projekt_phase, questions).call,
      questions: themes
    }
  rescue StandardError => e
    Rails.logger.warn("[Mitmachbox AI] open answer themes failed: #{e.class.name}")
    previous
  end

  # Builds the AI keys of a Mitmachbox row from its stored stats. It does not
  # go through run, which would read the platform live: a regenerate makes no
  # call to it (only the free texts are read live, when the phase's switch for
  # them is on). Without AI or without stored stats there is nothing to build,
  # and a row an earlier request left on "processing" is given back its state.
  def regenerate_mitmachbox_ai_stats
    stats = existing_data[:stats]

    if !Ai::Settings.ai_available? || stats.blank?
      release_stuck_row if @row.processing?
      return @row
    end

    previous_status = @row.processing? ? :completed : @row.status
    @row.update!(status: :processing)

    @row.update!(
      status: :completed,
      generated_at: Time.current,
      data: existing_data.except(:open_answer_themes).merge(build_mitmachbox_ai_data(stats)).deep_stringify_keys
    )

    @row
  rescue StandardError => e
    @row.update(status: previous_status) if previous_status
    Rails.logger.error(
      "[Evaluation] Phase generation failed for row ##{@row.id} (phase ##{@projekt_phase.id}): #{e.class.name}"
    )

    raise
  end

  def build_ai_data(base)
    refresh_ai_stats

    ai_data = collect_ai_data

    {
      ai_stats: ai_data[:ai_stats],
      ai_stats_refreshed_at: ai_data[:ai_stats_refreshed_at],
      evaluation_summary: generate_phase_evaluation_summary(base),
      short_summary: generate_phase_short_summary(base),
      **generate_phase_key_findings(base),
      ai_generated_at: Time.current.iso8601
    }
  end

  def existing_data
    (@row.data || {}).deep_symbolize_keys
  end

  def mitmachbox_phase?
    @projekt_phase.is_a?(ProjektPhase::MitmachboxPhase)
  end

  def release_stuck_row
    @row.update!(status: @row.data.present? ? :completed : :pending)
  end

  # An error of the Mitmachbox platform is logged by its class only: its
  # message can carry what the platform answered.
  def error_detail(error)
    error.is_a?(Mitmachbox::Error) ? error.class.name : error.message
  end

  def supported_phase_type?
    ProjektEvaluations::AggregateStatistics::PHASE_COLLECTORS.key?(@projekt_phase.type)
  end

  def refresh_ai_stats
    return if ProjektPhaseStats::FullStatsCollector::SUPPORTED_PHASES.none? { |k| @projekt_phase.is_a?(k) }

    AiAnalytics::ProjektPhaseStatsRefresh.perform_now(@projekt_phase.id)
    @projekt_phase.reload
  rescue StandardError => e
    Rails.logger.warn(
      "[Evaluation] ai_stats refresh failed for phase ##{@projekt_phase.id}: #{e.message}"
    )
  end

  def aggregate_phase_stats
    ProjektEvaluations::AggregateStatistics.new(@projekt_phase.projekt).call_for_phase(@projekt_phase)
  end

  def collect_ai_data
    {
      ai_stats: @projekt_phase.ai_stats,
      ai_stats_refreshed_at: @projekt_phase.ai_stats_refreshed_at&.iso8601
    }
  end

  def generate_phase_evaluation_summary(phase)
    case phase[:phase_type]
    when "ProjektPhase::ProposalPhase"
      ProjektEvaluations::GenerateProposalPhaseSummary.call(
        phase[:stats], projekt_phase: @projekt_phase
      )
    when "ProjektPhase::VotingPhase"
      ProjektEvaluations::GenerateVotingPhaseSummary.call(
        phase[:stats], projekt_phase: @projekt_phase
      )
    end
  end

  def generate_phase_key_findings(phase)
    generator = ProjektEvaluations::GeneratePhaseKeyFindings.new(phase, projekt_phase: @projekt_phase)

    { key_findings: generator.call, key_findings_themes: generator.themes }
  end

  def generate_phase_short_summary(phase)
    ProjektEvaluations::GeneratePhaseShortSummary.call(phase, projekt_phase: @projekt_phase)
  rescue StandardError => e
    Rails.logger.warn("[Evaluation] Phase short summary generation failed: #{e.message}")
    nil
  end
end
