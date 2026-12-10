# frozen_string_literal: true

# The map above a list, shown and hidden by the switch "Karte" in the toolbar of the list
# (Resources::List::ToolbarComponent, map:). A visitor who hid or showed the map keeps that
# choice in a cookie, like the switch between tiles and rows. Until then the default decides.
class Resources::List::MapPanelComponent < ApplicationComponent
  # What the panel and its switch in the toolbar share on the list page of a module
  # (:proposals): the id of the panel and the cookie of the choice.
  def self.switch_for(name)
    { id: "#{name.to_s.dasherize}-map-panel", cookie: "#{name}_map_collapsed" }
  end

  def self.collapsed?(cookies, cookie:, collapsed_by_default: false)
    choice = cookies[cookie]

    %w[true false].include?(choice) ? choice == "true" : collapsed_by_default
  end

  def initialize(id:, cookie:, collapsed_by_default: false)
    @id = id
    @cookie = cookie
    @collapsed_by_default = collapsed_by_default
  end

  def collapsed?
    self.class.collapsed?(helpers.cookies, cookie: @cookie, collapsed_by_default: @collapsed_by_default)
  end

  def call
    tag.div(content, id: @id, class: "list-map-panel js-list-map-panel", hidden: collapsed?)
  end
end
