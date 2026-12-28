class Pages::Projekts::PhaseHeadComponent < ApplicationComponent
  renders_one :action
  renders_one :details
  renders_one :subnav
  # With one phase only the project page has no phase bar: its name stands visibly in the head
  # (Pages::Projekts::PhaseHeadTitleComponent, Tobias, 05.12.2026, galerie/eine-phase).
  renders_one :title
  attr_reader :phase

  # The head of the opened phase on a project page, a slim band light in the colour of the
  # client (Tobias, 05.12.2026: the white card was too bulky): on the left the sections of the
  # phase (overview, evaluation) where it has them, then in one line who may take part, a
  # time line from start to end with the days left and on the right the button of the phase.
  # The bar of a list right below it hangs on the band: one card (_phase_head.scss).
  # A phase without both dates tells its time beside who may take part. The name of the phase
  # stands on its tab in the phase bar and is not shown a second time (Tobias, 05.12.2026);
  # it stays as the heading for screen readers.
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

    # Beside the line: the days left, or for a finished phase only that it is over, since its
    # end date already stands at the end of the line (Tobias, 05.12.2026: the date twice and
    # crowded at the end).
    def status
      return t("custom.projekt_phases.head.finished") if end_date < Date.current

      helpers.format_date_range(start_date, end_date)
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
