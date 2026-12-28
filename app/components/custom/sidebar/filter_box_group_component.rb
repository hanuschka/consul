# frozen_string_literal: true

# One group of Sidebar::FilterBoxComponent: a native disclosure (details/summary), so it
# opens by keyboard and screen readers announce it as collapsed or expanded.
#
# title:          name of the filter
# param_keys:     query params this filter owns (arrays without "[]"), for "Zurücksetzen"
# summary:        state shown on the right, e.g. "Alle Gebiete"; default "n gewählt"/"keine"
# selected_count: how many choices are active (0 = filter not in use)
# trailing:       the box shows the group below all others, wherever the view names it,
#                 and it never stands open just for being the first ("Meine Beiträge")
class Sidebar::FilterBoxGroupComponent < ApplicationComponent
  attr_reader :selected_count, :param_keys
  attr_writer :first

  def initialize(title:, param_keys:, summary: nil, selected_count: 0, trailing: false)
    @title = title
    @summary = summary
    @selected_count = selected_count.to_i
    @param_keys = Array(param_keys)
    @trailing = trailing
    @first = false
  end

  def render?
    content.to_s.strip.present?
  end

  def trailing?
    @trailing
  end

  private

    def open?
      @selected_count.positive? || (@first && !trailing?)
    end

    def summary
      @summary.presence ||
        if @selected_count.positive?
          t("custom.sidebar_filter.box.selected", count: @selected_count)
        else
          t("custom.sidebar_filter.box.none")
        end
    end
end
