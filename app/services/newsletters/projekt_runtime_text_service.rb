# The runtime of a projekt as fixed dates ("1. März 2026 bis 30. Juni 2026"),
# for text that is read later, like an email, where a relative phrase such as
# "noch 12 Tage" would already be wrong. Returns nil when no date is set.
class Newsletters::ProjektRuntimeTextService < ApplicationService
  def initialize(projekt)
    @start_date = projekt.total_duration_start
    @end_date = projekt.total_duration_end
  end

  def call
    if @start_date.present? && @end_date.present?
      runtime_text("range", start: format_date(@start_date), end: format_date(@end_date))
    elsif @start_date.present?
      runtime_text("from", start: format_date(@start_date))
    elsif @end_date.present?
      runtime_text("until", end: format_date(@end_date))
    end
  end

  private

    def format_date(date)
      I18n.l(date.to_date, format: :long)
    end

    def runtime_text(key, **options)
      I18n.t("custom.newsletters.projekt_block.runtime.#{key}", **options)
    end
end
