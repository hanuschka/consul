class Pages::Projekts::PhaseHeadComponent < ApplicationComponent
  renders_one :action
  renders_one :details
  attr_reader :phase

  # The head of the opened phase on a project page: its name, its time, who may take part, and
  # on the right the button of the phase.
  def initialize(phase)
    @phase = phase
  end

  private

    # On a phone the fixed bar at the bottom carries the button wherever the phase has one there.
    def action_classes
      classes = ["phase-head--action"]
      classes << "hide-on-small-tablet" if phase.sidebar_cta_kind.present?
      classes.join(" ")
    end
end
