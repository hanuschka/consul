# What a template draft will create, shown in the confirm dialog of the chat and
# on the review page where the AI is switched off.
class Adm::Projekts::Imports::TemplateSummaryComponent < ApplicationComponent
  def initialize(draft:)
    @draft = draft
  end

  private

    attr_reader :draft

    def phases
      @phases ||= draft.phase_summaries
    end

    def content_block_count
      draft.bundle["content_blocks"].size
    end

    def period(dates)
      helpers.import_summary_period(dates&.begin, dates&.end)
    end

    # An event lasts a day; naming it twice would read like a period.
    def phase_period(phase)
      dates = phase.period
      return if dates.blank?

      dates.begin == dates.end ? period(dates.begin..nil) : period(dates)
    end
end
