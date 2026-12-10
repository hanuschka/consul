# The start page of the Mitmachbox area: four figures (answers today, boxes in
# use, open alerts, next return), the running surveys, their boxes, the answers
# of the last 14 days and every Mitmachbox phase of the instance. Each platform
# read is its own section: one failing read leaves the rest on the page.
module Adm
  module MitmachboxInstance
    class OverviewController < BaseController
      TREND_DAYS = 14

      def show
        @surveys = section_data { list_of(hash_of(mitmachbox_client.running_surveys.find)["surveys"]) }
        @trend = section_data do
          trend_days(hash_of(mitmachbox_client.response_activity.find(days: TREND_DAYS)))
        end
        @open_alerts = section_data { open_alerts_count }
        # { value: } so that "no return due" (value nil) differs from a failed read (nil).
        @next_return = section_data { { value: next_return } }
        @phases = mitmachbox_phases
        @survey_phases = survey_phases(@phases)
      end

      private

        # The number of open alerts from the meta of a one-entry page; nil when
        # the platform sends none.
        def open_alerts_count
          total = hash_of(hash_of(mitmachbox_client.alerts.list(page: 1, per_page: 1))["meta"])["total_count"]
          total.is_a?(Integer) ? total : nil
        end

        # The loan summary's next return of this year (as the tab Boxen & Leihe
        # reads it), nil when none is due.
        def next_return
          value = hash_of(mitmachbox_client.loan_summary.find(year: ::Mitmachbox.time_zone.today.year))["next_return"]
          value.is_a?(Hash) ? value : nil
        end

        # The phase of each platform survey, by its id as the phase stores it:
        # { "7" => phase }. Of two phases with the same survey the older one.
        def survey_phases(phases)
          phases.select { |phase| phase.mitmachbox_survey_id.present? }
                .sort_by(&:id).reverse.index_by { |phase| phase.mitmachbox_survey_id.to_s }
        end

        # Every Mitmachbox phase of the instance: running first, then planned,
        # not activated and finished, each by its start.
        def mitmachbox_phases
          ProjektPhase::MitmachboxPhase.joins(:projekt).includes(:projekt).to_a.sort_by do |phase|
            state = helpers.mitmachbox_instance_phase_state(phase)
            [Adm::MitmachboxInstanceHelper::PHASE_STATES.index(state), phase.start_date || Date.new(9999), phase.id]
          end
        end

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
