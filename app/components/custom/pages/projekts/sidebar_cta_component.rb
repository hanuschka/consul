class Pages::Projekts::SidebarCtaComponent < ApplicationComponent
  delegate :format_date, to: :helpers

  def initialize(projekt_phase = nil)
    @projekt_phase = projekt_phase
  end

  def render?
    @projekt_phase&.sidebar_cta_kind.present?
  end

  # The last day of a running phase: the card says until when taking part is possible.
  def deadline
    return unless @projekt_phase.current? && @projekt_phase.end_date.present?

    @projekt_phase.end_date
  end
end
