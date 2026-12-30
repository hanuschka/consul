# frozen_string_literal: true

# Chips for keywords (categories, labels, topics, ...), one group of
# Sidebar::FilterBoxComponent (render it through shared/sidebar_filter/box/_chips). Each
# chip is a real checkbox; every change reloads the list (sidebar_filter_component.js).
#
# identifier: name of the query param
# options:    [[label, value, { icon:, color: } (optional, from the backend)], ...]
# selected:   values that are chosen
# id_prefix:  prefix of the input ids
# join:       nil sends identifier[]=1&identifier[]=2, "," sends identifier=1,2
# single:     only one chip at a time, sent as identifier=1; a second click takes it back
class Sidebar::ChipFilterComponent < ApplicationComponent
  def initialize(identifier:, options:, title:, id_prefix:, selected: [], join: nil, single: false)
    @identifier = identifier
    @options = options
    @title = title
    @id_prefix = id_prefix
    @selected = Array(selected).map(&:to_s)
    @single = single
    @join = single ? "," : join
  end

  def render?
    @options.any?
  end

  private

    def checked?(value)
      @selected.include?(value.to_s)
    end

    def input_id(index)
      "#{@id_prefix}_#{index}"
    end

    # A symbol with its colour, or a plain dot in the colour; nothing without either.
    def mark(look)
      look ||= {}

      if look[:icon].present?
        tag.i(class: "filter-chip--icon fas fa-#{look[:icon]}",
              style: ("color:#{look[:color]}" if look[:color].present?), "aria-hidden": true)
      elsif look[:color].present?
        tag.span(class: "filter-chip--dot", style: "background:#{look[:color]}", "aria-hidden": true)
      end
    end
end
