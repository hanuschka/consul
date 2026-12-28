# The timeline of the results tab, from the platform's results hash (string
# keys). Daily view: the 14 local days of results["daily"]. Hourly view: the 24
# hours of one day, summed from results["hourly"] (only hours with answers,
# already local time, "YYYY-MM-DDTHH:00"). Ported from the platform's
# web/src/components/results/ResponseTimeline.tsx; all calendar math is on
# plain dates, so no time zone leaks in.
class Mitmachbox::ResultsTimeline
  HOURS = 24
  SCOPE = "adm.projekts.phases.mitmachbox_results.timeline".freeze

  def initialize(results, view:, day:)
    @daily = results["daily"]
    @hourly = Array(results["hourly"])
    @hourly_view = view.to_s == "hourly"
    @requested_day = day
  end

  def labels
    hourly_view? ? (0...HOURS).map { |hour| I18n.t("#{SCOPE}.hour_label", hour: hour) } : daily_labels
  end

  def values
    hourly_view? ? (hours_by_day[day] || Array.new(HOURS, 0)) : daily_counts
  end

  # The requested day if it lies between the first and the last day with
  # answers, else the last day with answers; nil when nothing was answered.
  def day
    return nil if hours_by_day.empty?

    first_day, last_day = days_with_answers.minmax
    @requested_day.is_a?(Date) && @requested_day.between?(first_day, last_day) ? @requested_day : last_day
  end

  def prev_day
    current = day
    current - 1 if current && current > days_with_answers.min
  end

  def next_day
    current = day
    current + 1 if current && current < days_with_answers.max
  end

  def title
    return hourly_title if hourly_view?

    daily_title
  end

  # Answers per day over the daily window, one decimal; nil in the hourly view.
  def average
    return nil if hourly_view? || daily_counts.empty?

    (daily_counts.sum.to_f / daily_counts.size).round(1)
  end

  def empty?
    @daily.nil? && @hourly.empty?
  end

  private

  def hourly_view?
    @hourly_view
  end

  def daily_counts
    @daily ? @daily["counts"] : []
  end

  def daily_from
    Date.iso8601(@daily["from"]) if @daily
  end

  def daily_labels
    weekdays = I18n.t("date.abbr_day_names")
    daily_counts.each_index.map do |index|
      date = daily_from + index
      "#{weekdays[date.wday]} #{date.strftime('%d.%m.')}"
    end
  end

  def daily_title
    return nil unless @daily

    last = daily_from + daily_counts.size - 1
    I18n.t("#{SCOPE}.daily_title", from: daily_from.strftime("%d.%m."), to: last.strftime("%d.%m.%Y"))
  end

  def hourly_title
    return nil unless day

    I18n.t("#{SCOPE}.hourly_title", day: day.strftime("%d.%m.%Y"))
  end

  def days_with_answers
    hours_by_day.keys
  end

  # { Date => [24 counts] }. Entries on the same hour of a day are summed: on
  # a clock change the platform may deliver one hour twice (or skip one).
  def hours_by_day
    @hours_by_day ||= @hourly.each_with_object({}) do |entry, days|
      date = Date.iso8601(entry["hour"][0, 10])
      days[date] ||= Array.new(HOURS, 0)
      days[date][entry["hour"][11, 2].to_i] += entry["count"]
    end
  end
end
