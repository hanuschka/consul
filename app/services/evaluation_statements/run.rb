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
      return false unless claim(projekt_phase, run, restart)

      restart ? queue_all(projekt_phase) : queue_failed(projekt_phase)
      EvaluationStatements::ExtractJob.perform_later(projekt_phase.id, run)
      true
    end

    # What was read before counts again instead of being read once more, with all
    # its corrections. CollectSources queues those whose text has changed.
    def keep_readings(sources)
      sources.where.not(text_digest: nil).update_all(status: "done")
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
      def claim(projekt_phase, run, restart)
        ProjektPhase.where(id: projekt_phase.id)
          .where(
            "evaluation_statements_status IS DISTINCT FROM 'processing' OR " \
            "evaluation_statements_active_at IS NULL OR evaluation_statements_active_at <= ?", STALE_AFTER.ago
          )
          .update_all(
            evaluation_statements_status: "processing", evaluation_statements_active_at: Time.current,
            evaluation_statements_run: run, evaluation_statements_restart: restart
          ) == 1
      end

      # The figures of an approved theme are wrong as soon as its contributions
      # are read again. The themes themselves stay until there are new ones.
      def queue_all(projekt_phase)
        EvaluationStatements.current_sources(projekt_phase).update_all(status: "pending")
        projekt_phase.evaluation_themes.approved.find_each(&:withdraw_approval!)
      end

      # Still pending are the contributions of a restart whose worker was killed.
      def queue_failed(projekt_phase)
        sources = EvaluationStatements.current_sources(projekt_phase)
        corrected = EvaluationStatement.corrected.select(:evaluation_source_id)

        keep_readings(sources.pending)
        keep_readings(sources.failed.where(id: corrected))
        sources.failed.update_all(status: "pending")
      end
  end

  # The state goes from one job of a run to the next: one call to a hanging
  # provider can use up a whole job.
  def initialize(projekt_phase, run, failures: 0, any_success: false, themes_built: false)
    @projekt_phase = projekt_phase
    @run = run
    @failures = failures
    @any_success = any_success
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
      remove_empty_themes if complete?
    end

    # Never one somebody has written an answer for. The statements of hidden and
    # withdrawn contributions do not keep a theme; they are grouped again should
    # their contributions come back.
    def remove_empty_themes
      used = EvaluationStatement.where(evaluation_source: sources).where.not(evaluation_theme_id: nil)
      empty = projekt_phase.evaluation_themes.untouched.where(response: nil)
        .where.not(id: used.select(:evaluation_theme_id)).to_a

      EvaluationStatement.where(evaluation_theme: empty).update_all(evaluation_theme_id: nil, assigned_at: nil)
      empty.each(&:destroy!)
    end

    # Only from what is new: a theme somebody has deleted must not come back from
    # the statements it left behind. These, and what the AI found no theme for,
    # are assigned once more together with the new ones.
    #
    # Without themes there is nothing to go on with, so one failure ends the run.
    # So does a restart that could not read anything: the old themes stay.
    def build_themes
      open_statements = restart? ? statements : ungrouped
      return if open_statements.none? && !restart?

      throw :ended, finish(:failed) if open_statements.none? && sources.failed.any?
      checkpoint
      known = restart? ? [] : themes
      new_themes = EvaluationStatements::BuildThemes.call(projekt_phase, open_statements, known: known)
      throw :ended, finish(:failed) if new_themes.nil?

      store(new_themes)
      statements.left_out.update_all(assigned_at: nil)
      @themes_built = true
    end

    # On a restart the old themes go in the moment their successors are there.
    def store(new_themes)
      EvaluationTheme.transaction do
        remove_old_themes if restart?
        new_themes.each { projekt_phase.evaluation_themes.create!(it) }
      end
    end

    def remove_old_themes
      EvaluationStatement.where(evaluation_source: projekt_phase.evaluation_sources)
        .update_all(evaluation_theme_id: nil, assigned_at: nil)
      projekt_phase.evaluation_themes.destroy_all
      projekt_phase.update_columns(evaluation_statements_restart: false)
    end

    # Kept on the phase and not in the job: a job whose worker was stopped comes
    # back with its old arguments, and must not replace the themes a second time.
    def restart?
      projekt_phase.evaluation_statements_restart?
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
      outdated_themes.each do |theme|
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
      EvaluationStatement.kept.where(evaluation_source: sources.done)
    end

    def ungrouped
      statements.ungrouped
    end

    # Themes nobody has touched whose statements are not those of their summary.
    def outdated_themes
      labels = statements.where.not(evaluation_theme_id: nil).order(:id)
        .pluck(:evaluation_theme_id, :label).group_by(&:first)

      projekt_phase.evaluation_themes.untouched.where(id: labels.keys).order(:id).reject do |theme|
        theme.summary_digest == EvaluationStatements::SummarizeTheme.digest(labels[theme.id].map(&:last))
      end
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
                                                     themes_built: @themes_built)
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
      sources.pending.order(:id)
    end

    def sources
      EvaluationStatements.current_sources(projekt_phase)
    end

    def characters(source)
      EvaluationStatements::ContributionText.new(source.source).text.length
    end

    # False when the run is over: finished, taken over by a newer one, or given
    # up as dead. Its themes may have been corrected since.
    def alive
      update_run(evaluation_statements_status: "processing", evaluation_statements_active_at: Time.current)
    end

    # A restart that fails before there are new themes leaves the old ones, and
    # with them what was read before.
    def finish(status)
      self.class.keep_readings(sources.where(status: %w[pending failed])) if status == :failed && restart? && alive

      update_run(evaluation_statements_status: status.to_s, evaluation_statements_finished_at: Time.current)
    end

    def update_run(attributes)
      ProjektPhase.evaluation_statements_processing
        .where(id: projekt_phase.id, evaluation_statements_run: @run)
        .where("evaluation_statements_active_at > ?", STALE_AFTER.ago)
        .update_all(attributes) == 1
    end
end
