class Pages::Projekts::PhaseHeadComponent < ApplicationComponent
  renders_one :action
  renders_one :details
  attr_reader :phase

  # The head of the opened phase on a project page, a white card (form B, decided 05.12.2026,
  # galerie/phasenseite): its name, who may take part, on the right the button of the phase,
  # and below a time line from start to end with the days left. A phase without both dates
  # tells its time beside who may take part.
  def initialize(phase)
    @phase = phase
  end

  def timeline?
    Pages::Projekts::PhaseSummaryComponent.time_kind(phase) == :range && phase.end_date.present?
  end

  private

    # Without a time line the time stands here; with one, only who may take part, and only a
    # phase with restrictions has that.
    def meta?
      !timeline? || phase.regular?
    end

    def start_date
      phase.start_date.to_date
    end

    def end_date
      phase.end_date.to_date
    end

    def start_label
      l(start_date, format: :date_only)
    end

    def end_label
      l(end_date, format: :date_only)
    end

    # How far the phase has come, in percent: 0 before its start, 100 after its end.
    def progress
      total = (end_date - start_date).to_i
      return 100 if total <= 0

      ((Date.current - start_date).to_i.clamp(0, total) * 100.0 / total).round
    end

    # On a phone the fixed bar at the bottom carries the button wherever the phase has one there.
    def action_classes
      classes = ["phase-head--action"]
      classes << "hide-on-small-tablet" if phase.sidebar_cta_kind.present?
      classes.join(" ")
    end
end
