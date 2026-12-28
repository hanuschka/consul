class Pages::Projekts::FooterPhaseTabComponent < ApplicationComponent
  delegate :phase_icon_class, to: :helpers
  attr_reader :phase, :default_projekt_phase

  # One phase in the phase bar of a project page: sign, name and number of contributions. Time
  # and who may take part stand in the head of the opened phase. admin_controls: a manager of the
  # project gets the button that opens the menu of the phase.
  # A visitor sees the phase in the bar (FooterPhasesComponent: active.frontend_visible).
  def self.visible_to_visitors?(phase)
    phase.publicly_visible? && !phase.is_a?(ProjektPhase::DebatePhase)
  end

  def initialize(phase, default_projekt_phase, namespace: nil, admin_controls: false)
    @admin_controls = admin_controls
    @phase = phase
    @default_projekt_phase = default_projekt_phase
    @projekt = phase.projekt
    @projekt_tree_ids = @projekt.all_children_ids.unshift(@projekt.id)
    @namespace = namespace
  end

  private

    def tab_url
      additional_params = { keep_scroll: true }

      projekt_phase_footer_tab_page_path(@projekt.page, phase, **additional_params)
    end

    def additional_classes
      base = "-#{phase.time_state}"
      base += " is-active" if selected?
      base += " -deactivated" unless phase.active?
      base += " -hidden-from-visitors" unless self.class.visible_to_visitors?(phase)
      base += " -default-phase" if @default_projekt_phase == phase

      base
    end

    def selected?
      phase.id == params[:projekt_phase_id].to_i
    end

    def resource_count
      @resource_count ||= phase.resource_count
    end

    # What is over carries a check, what is still to come a clock, what runs the sign of its kind.
    def icon_class
      case phase.time_state
      when :finished then "fas fa-check"
      when :upcoming then "far fa-clock"
      else "fas #{phase_icon_class(phase)}"
      end
    end

    # Said aloud where the sign alone tells it.
    def state_text
      return if phase.time_state == :running

      t("custom.projekt_phases.tabs.state.#{phase.time_state}")
    end

    def tab_title
      @phase.title
    end
end
