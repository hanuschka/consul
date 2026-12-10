# frozen_string_literal: true

# The table of the deficiency reports: Meldung, Status (straight after the title, it matters
# most), Kategorie, Gemeldet and, only where reports can be rated, Bewertung with its two
# buttons. On a phone the status stands right of the title.
class DeficiencyReports::TableComponent < Resources::List::TableComponent
  def columns
    @columns ||= [
      column(:title, t("custom.list_views.columns.report")),
      (column(:status, t("custom.list_views.columns.status"), phone: :value) if any_status?),
      (column(:category, t("custom.list_views.columns.category"), phone: :meta) if any_category?),
      column(:reported, t("custom.list_views.columns.reported"), order: "newest", phone: :meta),
      (column(:rating, t("custom.list_views.columns.rating"), numeric: true) if rating?),
      (column(:action) if rating?)
    ].compact
  end

  def default_caption
    t("custom.list_views.captions.reports")
  end

  def title(report)
    report.title
  end

  def url(report)
    helpers.deficiency_report_path(report)
  end

  # The status in the colour the backend gives it.
  def cell_status(report)
    status(report.status.title, report.status.color.presence || :grey) if report.status.present?
  end

  def cell_category(report)
    quiet(report.category.name) if report.category.present?
  end

  def cell_reported(report)
    quiet(l(report.created_at, format: :date_only))
  end

  def live_columns
    [:rating]
  end

  def cell_rating(report)
    rating(report.cached_votes_up, report.cached_votes_down)
  end

  # The two buttons of the tile, made small; the answer of a vote finds them by their id.
  def cell_action(report)
    tag.div(id: "#{dom_id(report)}_votes", class: "supports-container") do
      render DeficiencyReports::VotesComponent.new(report, card: true)
    end
  end

  private

    def rating?
      helpers.deficiency_reports_feature?("allow_voting")
    end

    def any_status?
      resources.any? { |report| report.status.present? }
    end

    def any_category?
      resources.any? { |report| report.category.present? }
    end
end
