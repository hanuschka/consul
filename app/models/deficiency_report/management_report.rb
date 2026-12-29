class DeficiencyReport::ManagementReport < ApplicationRecord
  KEY_FIGURE_BLOCKS = %w[incoming_and_closed open_and_overdue].freeze
  DISTRIBUTION_BLOCKS = %w[status_overview top_categories].freeze

  belongs_to :report_profile, class_name: "DeficiencyReport::ReportProfile"

  enum :status, {
    pending: "pending",
    processing: "processing",
    completed: "completed",
    failed: "failed"
  }

  enum :trigger, {
    manual: "manual",
    scheduled: "scheduled"
  }

  validates :profile_name, :period_start, :period_end, presence: true

  scope :newest_first, -> { order(created_at: :desc) }
  scope :sent, -> { where.not(sent_at: nil) }

  def self.start_for(profile, trigger:, deliver:, now: Time.current)
    create!(
      report_profile: profile,
      profile_name: profile.name,
      building_blocks: profile.building_blocks,
      period_start: profile.next_period_start(now),
      period_end: now,
      trigger: trigger,
      deliver: deliver
    ).tap(&:generate_later)
  end

  def retry!
    update!(status: :pending, error_message: nil)
    generate_later
  end

  def deliverable?
    completed? && deliver? && sent_at.nil?
  end

  def generate_later
    DeficiencyReports::GenerateManagementReportJob.perform_later(id)
  end

  def period
    period_start..period_end
  end

  def section_for(building_block)
    sections.find { |section| section["building_block"] == building_block }
  end

  def statements_for(building_block)
    section_for(building_block)&.fetch("statements", []) || []
  end

  def figure_rows(building_block)
    data = figures[building_block]
    return [] if data.blank?

    scope = "adm.deficiency_reports.management_reports.figures"

    case building_block
    when "incoming_and_closed"
      %w[incoming closed].map { |key| key_figure_row(key, data) }
    when "open_and_overdue"
      %w[open overdue].map { |key| key_figure_row(key, data) }
    when "status_overview", "top_categories"
      data.map { |row| { label: row["name"], value: row["count"] } }
    when "notable_items"
      data.map do |row|
        comments = I18n.t("#{scope}.comments", count: row["comments"])
        supports = I18n.t("#{scope}.supports", count: row["supports"])

        { label: row["title"], report_id: row["id"], comments: comments, supports: supports,
          value: "#{comments}, #{supports}" }
      end
    else
      []
    end
  end

  def key_figures
    rows = (building_blocks & KEY_FIGURE_BLOCKS).flat_map { |building_block| figure_rows(building_block) }

    rows.map { |row| row.merge(warning: row[:key] == "overdue" && row[:value].to_i.positive?) }
  end

  # The rows of a distribution with the length of their bar in percent of the largest value.
  def bar_rows(building_block)
    rows = figure_rows(building_block)
    maximum = rows.map { |row| row[:value].to_i }.max.to_i

    rows.map { |row| row.merge(percent: maximum.zero? ? 0 : (row[:value].to_i * 100.0 / maximum).round) }
  end

  def source_report_ids
    sections.flat_map { |section| Array(section["statements"]) }
            .flat_map { |statement| Array(statement["report_ids"]) }.uniq
  end

  def period_text
    [period_start, period_end].map { |time| I18n.l(time.to_date, format: :long) }.join(" – ")
  end

  private

    def key_figure_row(key, data)
      { key: key, label: I18n.t("adm.deficiency_reports.management_reports.figures.#{key}"), value: data[key],
        change: change_text(data[key], data["#{key}_previous_period"]) }
    end

    # Reports created before the comparison existed have no previous value.
    def change_text(value, previous)
      return if value.nil? || previous.nil?

      scope = "adm.deficiency_reports.management_reports.figures"
      difference = value - previous
      return I18n.t("#{scope}.unchanged") if difference.zero?

      I18n.t("#{scope}.changed", difference: "#{difference.positive? ? "+" : "−"}#{difference.abs}")
    end
end
