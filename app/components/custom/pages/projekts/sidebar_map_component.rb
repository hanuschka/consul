class Pages::Projekts::SidebarMapComponent < ApplicationComponent
  delegate :get_projekt_affiliation_name, to: :helpers
  attr_reader :projekt

  def initialize(projekt, default_phase_name)
    @projekt = projekt
    @default_phase_name = default_phase_name
  end

  # On the redesigned pages the small map is a preview and the larger view is opened by a
  # button (custom_pages.js): there the knobs of the map are within reach of the keyboard.
  def keyboard_controls?
    Setting.new_design_enabled?
  end
end
