class Pages::Projekts::SidebarCtaComponent < ApplicationComponent
  delegate :format_date, to: :helpers

  def initialize(projekt_phase = nil)
    @projekt_phase = projekt_phase
  end

  def render?
    return false if cta_kind.blank?
    return true if cta_kind != :new_button

    new_button.present?
  end

  # The last day of a running phase: the card says until when taking part is possible.
  def deadline
    return unless @projekt_phase.current? && @projekt_phase.end_date.present?

    @projekt_phase.end_date
  end

  private

    def cta_kind
      @projekt_phase&.sidebar_cta_kind
    end

    def new_button
      @new_button ||= render(Shared::NewButtonComponent.new(projekt_phase: @projekt_phase))
    end
end
