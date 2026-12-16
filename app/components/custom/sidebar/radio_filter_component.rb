# frozen_string_literal: true

# Dot list for a single choice, one group of Sidebar::FilterBoxComponent (render it through
# shared/sidebar_filter/box/_radio). Choosing a row reloads the list
# (sidebar_filter_component.js): the first row removes the param, every other row sets it.
#
# identifier:  name of the query param
# options:     [[label, value], ...]
# selected:    current value of the param (nil = first row)
# all_label:   text of the first row, default "Alle"
# all_value:   value of the first row; it never reaches the address
# clear:       further params a choice removes, e.g. the end of a date range
# extra_label: text of a last row that reloads nothing but opens the block given to the
#              component, e.g. the two date fields of "Eigener Zeitraum"
# extra_open:  the last row is the chosen one
class Sidebar::RadioFilterComponent < ApplicationComponent
  def initialize(identifier:, title:, options: [], selected: nil, all_label: nil, all_value: "all",
                 clear: [], extra_label: nil, extra_open: false)
    @identifier = identifier
    @title = title
    @options = options
    @selected = selected
    @all_label = all_label
    @all_value = all_value.to_s
    @clear = Array(clear)
    @extra_label = extra_label
    @extra_open = extra_label.present? && extra_open
  end

  def render?
    @options.any?
  end

  # A row other than the first one is chosen.
  def active?
    selection != @all_value
  end

  # Text of the chosen row, shown on the closed group.
  def selected_label
    return @extra_label if @extra_open

    rows.find { |_, value| value.to_s == selection }&.first
  end

  private

    def rows
      [[all_label, @all_value]] + @options
    end

    def all_label
      @all_label.presence || I18n.t("custom.sidebar_filter.box.all")
    end

    def selection
      return if @extra_open

      chosen = @selected.to_s
      @options.any? { |_, value| value.to_s == chosen } ? chosen : @all_value
    end

    def extra_id
      "#{@identifier}_extra"
    end
end
