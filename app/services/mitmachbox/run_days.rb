# The answers per calendar day over the whole run of a Mitmachbox version, from
# the stored results["hourly"]: [{ "hour" => "YYYY-MM-DDTHH:00", "count" => n }],
# local time, only hours with answers. results["daily"] is no help for an
# evaluation: the platform sends only the last 14 days ending today.
#
# Days run from the first to the last day with answers, inclusive, and the days
# in between without answers count 0. Plain Date math, no time zones (the hours
# are already local). Malformed entries (not a hash, no parsable hour, no
# positive count) are skipped.
#
#   Mitmachbox::RunDays.call(results) # => { dates: [Date, ...], counts: [Integer, ...] }
#
# Both arrays are empty when there is no hourly data.
class Mitmachbox::RunDays
  def self.call(results)
    new(results).call
  end

  def initialize(results)
    @hourly = results.is_a?(Hash) ? results["hourly"] : nil
  end

  def call
    return { dates: [], counts: [] } if per_day.empty?

    first_day, last_day = per_day.keys.minmax
    dates = (first_day..last_day).to_a

    { dates: dates, counts: dates.map { |date| per_day.fetch(date, 0) } }
  end

  private

    # { Date => Integer }, entries of the same day summed.
    def per_day
      @per_day ||= Array(@hourly).each_with_object({}) do |entry, days|
        next unless entry.is_a?(Hash)

        count = Integer(entry["count"], exception: false).to_i
        date = parse_day(entry["hour"])
        next unless date && count.positive?

        days[date] = days.fetch(date, 0) + count
      end
    end

    def parse_day(hour)
      Date.iso8601(hour[0, 10]) if hour.is_a?(String)
    rescue ArgumentError
      nil
    end
end
