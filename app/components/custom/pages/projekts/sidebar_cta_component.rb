class Pages::Projekts::SidebarCtaComponent < ApplicationComponent
  delegate :format_date, to: :helpers

  def initialize(projekt_phase = nil)
    @projekt_phase = projekt_phase
  end

  # The kinds that invite to take part in the phase itself: once the phase is over there is
  # nothing left to take part in. A create button tells on its own why it no longer works,
  # and a budget goes by its own stages.
  INVITING_KINDS = %i[link poll].freeze

  def render?
    return false if cta_kind.blank?
    return false if cta_kind.in?(INVITING_KINDS) && @projekt_phase.expired?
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
