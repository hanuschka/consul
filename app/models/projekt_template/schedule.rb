# Places the dates of a template inside the period of one projekt. They keep
# their proportions, with two exceptions: a phase the law gives a minimum
# duration is never shortened below it, and a milestone that stands for the
# start or the end of a phase moves along with that phase.
#
# `overrides` holds the dates the admin set by hand, by the id of what they
# belong to: a phase ("survey") or a numbered entry ("events.1"), which has a
# start_date only. The stages of a budget are such entries: each one lasts until
# the next one begins.
class ProjektTemplate::Schedule
  attr_reader :template, :starts_on, :ends_on

  def initialize(template:, starts_on:, ends_on:, removed_phases: [], overrides: {})
    @template = template
    @starts_on = starts_on
    @ends_on = ends_on
    @removed_phases = removed_phases
    @overrides = overrides
  end

  # Nil for a phase without a duration of its own.
  def phase_period(key)
    phase = template.phase(key)
    return if phase["starts_on"].blank?

    override = overrides[key]
    return Date.iso8601(override["start_date"])..Date.iso8601(override["end_date"]) if override.present?

    with_minimum_duration(phase, scaled_period(phase))
  end

  def milestone_date(key, number)
    override = overrides.dig("#{key}.#{number}", "start_date")
    return Date.iso8601(override) if override.present?

    milestone = template.phase(key)["milestones"][number - 1]
    return start_of(milestone["with_start_of"]) if part_of_projekt?(milestone["with_start_of"])

    date = scaled(milestone["date"])
    return date if !part_of_projekt?(milestone["not_before_end_of"])

    [date, phase_period(milestone["not_before_end_of"]).end].max
  end

  def stage_period(key, number)
    starts = stage_starts(key)
    first_day = starts[number - 1]
    last_day = starts[number] ? starts[number] - 1 : [phase_period(key).end, first_day].max

    first_day..last_day
  end

  def event_date(key, number)
    override = overrides.dig("#{key}.#{number}", "start_date")
    return Date.iso8601(override) if override.present?

    on_a_weekday(within_projekt(scaled(event(key, number)["date"])))
  end

  def event_period(key, number)
    date = event_date(key, number)
    starts_at, ends_at = %w[start_time end_time].map do |name|
      Time.zone.parse("#{date.iso8601} #{event(key, number)[name]}")
    end

    start_time = overrides.dig("#{key}.#{number}", "start_time")
    return [starts_at, ends_at] if start_time.blank?

    new_start = Time.zone.parse("#{date.iso8601} #{start_time}")
    [new_start, new_start + (ends_at - starts_at)]
  end

  # The phases that have to stay open for a minimum time and do not, either
  # because the projekt is too short or because the admin set them so.
  def too_short_phases
    template.phases.pluck("key").select do |key|
      phase = template.phase(key)
      next false if phase["minimum_months"].blank? || !part_of_projekt?(key)

      period = phase_period(key)
      period.end < minimum_end(phase, period.begin)
    end
  end

  # What a mark such as {{survey.end}} stands for; nil when it names nothing.
  def value(mark)
    key, *path = mark.split(".")
    return if template.phase(key).blank?
    return template.phase_id(key).to_s if path == ["id"]

    number = path.shift.to_i if path.first.match?(/\A[1-9]\d*\z/)
    return stage_value(key, number, path.first) if number && template.phase(key)["budget"].present?

    entry_value(key, number || 1, path.first)
  end

  private

    attr_reader :removed_phases, :overrides

    def entry_value(key, number, name)
      phase = template.phase(key)

      if phase["events"].to_a[number - 1].present?
        event_value(key, number, name)
      elsif phase["milestones"].to_a[number - 1].present?
        date_value(milestone_date(key, number), name)
      elsif phase["starts_on"].present?
        period_value(phase_period(key), name)
      end
    end

    def stage_value(key, number, name)
      return if number > template.phase(key)["budget"]["stages"].size

      period_value(stage_period(key, number), name)
    end

    def event_value(key, number, name)
      return event_period(key, number).first.strftime("%H:%M") if name == "time"

      date_value(event_date(key, number), name)
    end

    def date_value(date, name)
      case name
      when "date" then date.strftime("%d.%m.%Y")
      when "month" then I18n.l(date, format: "%B %Y", locale: template.locale)
      end
    end

    def period_value(period, name)
      case name
      when "start" then period.begin.strftime("%d.%m.%Y")
      when "start_short" then period.begin.strftime("%d.%m.")
      when "end" then period.end.strftime("%d.%m.%Y")
      end
    end

    def event(key, number)
      template.phase(key)["events"][number - 1]
    end

    # The id of a phase or of one of its stages ("budget.3").
    def part_of_projekt?(id)
      id.present? && removed_phases.exclude?(id.split(".").first)
    end

    def start_of(id)
      key, number = id.split(".")

      number ? stage_period(key, number.to_i).begin : phase_period(key).begin
    end

    # Every stage gets at least a day and they stay in order, whatever the length
    # of the phase and the dates set by hand.
    def stage_starts(key)
      period = phase_period(key)
      stages = template.phase(key)["budget"]["stages"]

      stages.each_with_index.with_object([]) do |(stage, index), starts|
        next starts << period.begin if index.zero?

        latest = period.end - (stages.size - 1 - index)
        starts << [[stage_start(key, stage, index + 1), latest].min, starts.last + 1].max
      end
    end

    # In proportion to the phase, so the stages move along when it is moved.
    def stage_start(key, stage, number)
      override = overrides.dig("#{key}.#{number}", "start_date")
      return Date.iso8601(override) if override.present?

      first_day, last_day = template.phase(key).values_at("starts_on", "ends_on")
        .map { |day| Date.iso8601(day) }
      period = phase_period(key)
      share = (Date.iso8601(stage["starts_on"]) - first_day) / (last_day - first_day)

      period.begin + (share * (period.end - period.begin)).round
    end

    def scaled_period(phase)
      within_projekt(scaled(phase["starts_on"]))..within_projekt(scaled(phase["ends_on"]))
    end

    def scaled(date)
      reference = template.reference_period
      share = (Date.iso8601(date) - reference.begin) / (reference.end - reference.begin)

      starts_on + (share * (ends_on - starts_on)).round
    end

    def within_projekt(date)
      date.clamp(starts_on, ends_on)
    end

    # Extended towards the end of the projekt first, then towards its start. A
    # projekt shorter than the minimum gives the phase all the time it has.
    def with_minimum_duration(phase, period)
      return period if phase["minimum_months"].blank?

      required_end = minimum_end(phase, period.begin)
      return period if period.end >= required_end
      return period.begin..required_end if required_end <= ends_on

      latest_start = [
        ends_on - phase["minimum_months"].months,
        ends_on - phase["minimum_days"].to_i.days
      ].min

      [latest_start, starts_on].max..ends_on
    end

    def minimum_end(phase, start)
      [start + phase["minimum_months"].months, start + phase["minimum_days"].to_i.days].max
    end

    def on_a_weekday(date)
      return date if !date.on_weekend?

      friday = date.prev_occurring(:friday)
      return friday if friday >= starts_on

      [date.next_occurring(:monday), ends_on].min
    end
end
