# frozen_string_literal: true

# Tick list for names (districts, kinds of participation, ...), one group of
# Sidebar::FilterBoxComponent (render it through shared/sidebar_filter/box/_checkboxes).
# Every tick reloads the list (sidebar_filter_component.js).
#
# identifier: name of the query param, sent as identifier[]
# options:    [[label, value, renderable shown after the label (optional)], ...]
# selected:   values that are ticked
# id_prefix:  prefix of the input ids
class Sidebar::CheckboxFilterComponent < ApplicationComponent
  def initialize(identifier:, options:, title:, id_prefix:, selected: [])
    @identifier = identifier
    @options = options
    @title = title
    @id_prefix = id_prefix
    @selected = Array(selected).map(&:to_s)
  end

  def render?
    @options.any?
  end

  private

    def checked?(value)
      @selected.include?(value.to_s)
    end

    def option_class(option)
      class_names("selected-option": checked?(option[1]), "filter-check-row -with-info": option[2])
    end
end
