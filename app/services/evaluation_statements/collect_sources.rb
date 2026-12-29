# Brings the evaluation sources of a phase in line with its contributions: new
# and edited texts become pending, everything else keeps its state. A failed one
# stays failed until somebody starts a new run: a run collects in each of its
# jobs, and would try the same contribution again and again. Nothing is sent to
# the AI here, and a text without a sentence never will be.
class EvaluationStatements::CollectSources < ApplicationService
  BATCH_SIZE = 500

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  def call
    remove_orphans

    contributions_of_phase = EvaluationStatements.contributions(projekt_phase)

    contributions_of_phase.find_in_batches(batch_size: BATCH_SIZE) do |contributions|
      sources = EvaluationStatements.sources_of(contributions).index_by(&:source_id)

      contributions.each { collect(it, sources[it.id]) }
    end
  end

  private

    attr_reader :projekt_phase

    def collect(contribution, source)
      source ||= projekt_phase.evaluation_sources.build(source: contribution)
      if source.persisted? && source.projekt_phase_id != projekt_phase.id
        # The themes stay behind in the phase the contribution came from. A
        # theme of this phase was chosen by hand since the move.
        source.evaluation_statements
          .excluding(EvaluationStatement.where(evaluation_theme: projekt_phase.evaluation_themes))
          .update_all(evaluation_theme_id: nil, assigned_at: nil)
      end
      source.projekt_phase = projekt_phase
      text = EvaluationStatements::ContributionText.new(contribution)
      source.status = :pending if source.text_digest != text.digest && !source.failed?

      if source.pending? && EvaluationStatements::Segmenter.call(text.text).empty?
        source.evaluation_statements.destroy_all
        source.assign_attributes(status: :done, text_digest: text.digest, analysed_at: Time.current)
      end

      source.save! if source.changed?
    end

    # A contribution removed without callbacks. A hidden one keeps its source:
    # it comes back with its statements when moderation shows it again.
    def remove_orphans
      projekt_phase.evaluation_sources.distinct.pluck(:source_type).each do |type|
        sources = projekt_phase.evaluation_sources.where(source_type: type)
        existing = type.constantize.unscoped.where(id: sources.select(:source_id)).select(:id)

        sources.where.not(source_id: existing).destroy_all
      end
    end
end
