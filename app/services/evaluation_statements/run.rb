# The run over a phase: read the pending contributions, then group their
# statements into themes. What is still open is always read from the database
# and stored batch by batch, so a run that is cut short goes on where it stopped
# and never pays for the same thing twice.
class EvaluationStatements::Run < ApplicationService
  BATCH_SIZE = 15
  BATCH_CHARACTERS = 12_000
  ASSIGN_BATCH_SIZE = 100
  # Three failed calls in a row mean the provider is down or refuses.
  MAX_FAILURES = 3
  # The rest goes into a new job. Leaves room for one last call with all of its
  # retries before Ai::Settings::JOB_MAX_RUN_TIME.
  TIME_BUDGET = 8.minutes
  # A run that has not moved for this long is dead, its worker was killed.
  STALE_AFTER = 30.minutes

  class << self
    # False when the evaluation is off or a run is already going on. With
    # restart everything is read and grouped again, otherwise only what is new,
    # edited or failed before.
    def start(projekt_phase, restart: false)
      return false unless EvaluationStatements.available? && EvaluationStatements.enabled_for?(projekt_phase)

      run = SecureRandom.hex(8)
      return false unless claim(projekt_phase, run)

      sources = EvaluationStatements.current_sources(projekt_phase)
      sources = sources.failed unless restart
      sources.update_all(status: "pending")
      # The figures of an approved theme are wrong as soon as its contributions
      # are read again. The themes themselves stay until there are new ones.
      projekt_phase.evaluation_themes.approved.find_each(&:withdraw_approval!) if restart

      EvaluationStatements::ExtractJob.perform_later(projekt_phase.id, run, restart: restart)
      true
    end

    def running?(projekt_phase)
      projekt_phase.evaluation_statements_processing? &&
        projekt_phase.evaluation_statements_active_at.to_i > STALE_AFTER.ago.to_i
    end

    # What the page shows: nil before the first run, "failed" also for a run
    # that died.
    def status(projekt_phase)
      return projekt_phase.evaluation_statements_status unless projekt_phase.evaluation_statements_processing?

      running?(projekt_phase) ? "processing" : "failed"
    end

    private

      # One statement, so of two clicks at the same moment only one wins.
      def claim(projekt_phase, run)
        ProjektPhase.where(id: projekt_phase.id)
          .where(
            "evaluation_statements_status IS DISTINCT FROM 'processing' OR " \
            "evaluation_statements_active_at IS NULL OR evaluation_statements_active_at <= ?", STALE_AFTER.ago
          )
          .update_all(
            evaluation_statements_status: "processing", evaluation_statements_active_at: Time.current,
            evaluation_statements_run: run
          ) == 1
      end
  end

  # The state goes from one job of a run to the next: one call to a hanging
  # provider can use up a whole job.
  def initialize(projekt_phase, run, failures: 0, any_success: false, restart: false, themes_built: false)
    @projekt_phase = projekt_phase
    @run = run
    @failures = failures
    @any_success = any_success
    @restart = restart
    @themes_built = themes_built
  end

  def call
    return unless alive
    return finish(:failed) unless EvaluationStatements.available?

    @deadline = TIME_BUDGET.from_now
    EvaluationStatements::CollectSources.call(projekt_phase)

    catch(:ended) do
      read_contributions
      group_statements
      finish(complete? ? :completed : :failed)
    end
  rescue StandardError
    finish(:failed)
    raise
  end

  private

    attr_reader :projekt_phase

    def read_contributions
      each_batch do |sources|
        checkpoint
        record(EvaluationStatements::ExtractBatch.call(projekt_phase, sources))
      end
    end

    def group_statements
      build_themes unless @themes_built
      assign_statements
      summarize_themes
      projekt_phase.evaluation_themes.untouched.where.missing(:evaluation_statements).destroy_all if complete?
    end

    # Without themes there is nothing to go on with, so one failure ends the run.
    def build_themes
      open_statements = @restart ? statements : ungrouped
      return if open_statements.none? && !@restart

      checkpoint
      known = @restart ? [] : themes
      new_themes = EvaluationStatements::BuildThemes.call(projekt_phase, open_statements, known: known)
      throw :ended, finish(:failed) if new_themes.nil?

      store(new_themes)
      @themes_built = true
    end

    # On a restart the old themes go in the moment their successors are there.
    def store(new_themes)
      EvaluationTheme.transaction do
        if @restart
          EvaluationStatement.where(evaluation_source: projekt_phase.evaluation_sources)
            .update_all(evaluation_theme_id: nil, assigned_at: nil)
          projekt_phase.evaluation_themes.destroy_all
        end

        new_themes.each { projekt_phase.evaluation_themes.create!(it) }
      end
    end

    # Twice, because now and then the model skips a statement of a batch.
    def assign_statements
      2.times do
        ungrouped.ids.sort.each_slice(ASSIGN_BATCH_SIZE) do |ids|
          checkpoint
          batch = ungrouped.where(id: ids).order(:id)
          record(EvaluationStatements::AssignThemes.call(projekt_phase, themes, batch))
        end
      end
    end

    def summarize_themes
      outdated_themes.to_a.each do |theme|
        checkpoint
        record(EvaluationStatements::SummarizeTheme.call(projekt_phase, theme,
                                                         statements.where(evaluation_theme: theme)))
      end
    end

    # Nothing is open, and at least something worked if there was anything to do.
    def complete?
      ungrouped.none? && outdated_themes.none? && (@failures.zero? || @any_success)
    end

    def themes
      projekt_phase.evaluation_themes.order(:id).to_a
    end

    # Of the contributions that count and have been read.
    def statements
      EvaluationStatement.kept.where(evaluation_source: EvaluationStatements.current_sources(projekt_phase).done)
    end

    def ungrouped
      statements.ungrouped
    end

    # Themes nobody has touched that got statements since their last summary.
    def outdated_themes
      newer = statements.joins(:evaluation_theme)
        .where("evaluation_themes.summarized_at IS NULL OR " \
               "evaluation_statements.assigned_at > evaluation_themes.summarized_at")

      projekt_phase.evaluation_themes.untouched.where(id: newer.select(:evaluation_theme_id)).order(:id)
    end

    # Before every call: the time of the job may be up, or a newer run may have
    # taken over.
    def checkpoint
      throw :ended, hand_over if @deadline.past?
      throw :ended unless alive
    end

    def record(success)
      if success
        @failures = 0
        @any_success = true
      else
        @failures += 1
        throw :ended, finish(:failed) if @failures == MAX_FAILURES
      end
    end

    def hand_over
      EvaluationStatements::ExtractJob.perform_later(projekt_phase.id, @run, @failures, @any_success,
                                                     restart: @restart, themes_built: @themes_built)
    end

    # At most BATCH_SIZE contributions and, unless one alone is longer,
    # BATCH_CHARACTERS characters at a time. Every batch is loaded right before
    # its call: what was hidden or withdrawn since the run started stays pending
    # and is not sent, and an edited text goes out in its new version.
    def each_batch
      ids = open_sources.ids

      while ids.any?
        candidates = ids.first(BATCH_SIZE)
        sources = open_sources.where(id: candidates)
          .includes(source: :translations).select(&:source)
        batch = within_limit(sources)
        last_id = batch.size < sources.size ? batch.last.id : candidates.last
        ids = ids.drop_while { it <= last_id }

        yield batch if batch.any?
      end
    end

    def within_limit(sources)
      length = 0

      sources.take_while.with_index do |source, index|
        length += characters(source)
        index.zero? || length <= BATCH_CHARACTERS
      end
    end

    def open_sources
      EvaluationStatements.current_sources(projekt_phase).pending.order(:id)
    end

    def characters(source)
      EvaluationStatements::ContributionText.new(source.source).text.length
    end

    # False when a newer run has taken over.
    def alive
      update_run(evaluation_statements_status: "processing", evaluation_statements_active_at: Time.current)
    end

    def finish(status)
      update_run(evaluation_statements_status: status.to_s, evaluation_statements_finished_at: Time.current)
    end

    def update_run(attributes)
      ProjektPhase.where(id: projekt_phase.id, evaluation_statements_run: @run).update_all(attributes) == 1
    end
end
