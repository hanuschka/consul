# frozen_string_literal: true

# A short list of facts about an entry under a title: a line per fact with a small round
# sign, the term in bold and its value behind it (ResourcePage::FactComponent). Who may take
# part (ResourcePage::ConditionsComponent) is such a list, "Auf einen Blick" of a plan another.
#
#   render ResourcePage::FactsComponent.new(title: "Auf einen Blick", side: true) do |facts|
#     facts.with_fact(icon: "fas fa-map-marker-alt", label: "Gebiet", text: "Altstadt")
#     facts.with_fact(icon: "fas fa-users", label: "Beteiligung") { value_with_a_button }
#   end
#
# items:      lines built elsewhere, each a hash of icon, label and text
# side:       the slim form of the side column, one line below the other
# title_id:   where a page shows several lists of the same kind, an id of its own
# html_class: what the place of the list adds (its distance, a line above it)
class ResourcePage::FactsComponent < ApplicationComponent
  renders_many :facts, ResourcePage::FactComponent

  attr_reader :title, :items

  def initialize(title:, items: [], heading_level: 2, side: false, title_id: nil, html_class: nil)
    @title = title
    @items = items
    @heading_level = heading_level
    @side = side
    @title_id = title_id
    @html_class = html_class
  end

  # A list whose lines all lack a value (FactComponent leaves those out) is not shown.
  def render?
    items.any? { |item| item[:text].present? } || facts.any?
  end

  def classes
    ["dt-detail-facts", @html_class, ("-side" if @side)].compact
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def title_id
    @title_id ||= "dt-detail-facts-#{SecureRandom.hex(4)}"
  end
end
