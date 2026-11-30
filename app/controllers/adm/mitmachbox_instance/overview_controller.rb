# Tab Übersicht: the running surveys of the organisation with their boxes, and
# the answers of the last 14 days. Each is its own section: one failing read
# leaves the other on the page.
module Adm
  module MitmachboxInstance
    class OverviewController < BaseController
      TREND_DAYS = 14

      def show
        @surveys = section_data { list_of(hash_of(mitmachbox_client.running_surveys.find)["surveys"]) }
        @trend = section_data do
          trend_days(hash_of(mitmachbox_client.response_activity.find(days: TREND_DAYS)))
        end
      end

      private

        # [{ date:, count: }] for each day, oldest first: the answers of all
        # surveys summed per day. The days run from "from"; without it they end
        # on "to" or today (Mitmachbox::TIME_ZONE).
        def trend_days(activity)
          series = list_of(activity["surveys"]).map { |survey| Array.wrap(survey["counts"]) }
          length = [series.map(&:size).max.to_i, TREND_DAYS].max
          first_day = trend_first_day(activity, length)

          Array.new(length) do |index|
            { date: first_day + index, count: series.sum { |counts| trend_count(counts[index]) } }
          end
        end

        # A day's count; anything that is not a number (an object, a list, a
        # string of text) reads as 0.
        def trend_count(value)
          value.is_a?(Numeric) && value.finite? ? value.to_i : 0
        end

        def trend_first_day(activity, length)
          from = parse_date(activity["from"])
          return from if from

          (parse_date(activity["to"]) || ::Mitmachbox.time_zone.today) - (length - 1)
        end

        def parse_date(value)
          Date.iso8601(value.to_s)
        rescue Date::Error
          nil
        end
    end
  end
end
