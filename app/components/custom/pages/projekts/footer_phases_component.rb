class Pages::Projekts::FooterPhasesComponent < ApplicationComponent
  STATES = %i[running upcoming finished].freeze

  attr_reader :projekt, :default_projekt_phase

  # The phase bar of a project page: all phases as tabs in one line. Once they no longer fit,
  # the script (App.PhaseTabs) shows arrows at the edges and the list of all phases.
  def initialize(projekt, default_projekt_phase, namespace: nil)
    @projekt = projekt
    @default_projekt_phase = default_projekt_phase
    @namespace = namespace
  end

  # The phases on the bar: a manager of the project sees the hidden ones as well.
  def self.bar_phases(projekt, admin_controls:)
    bar_phases_scope(projekt, admin_controls: admin_controls)
      .includes(:translations, :age_restriction)
      .to_a
  end

  # The same phases as a relation, for lookups and the tab positions of the
  # sidebar and banner links (ApplicationHelper#footer_projekt_phases).
  def self.bar_phases_scope(projekt, admin_controls:)
    phases = projekt.projekt_phases

    admin_controls ? phases : phases.active.frontend_visible
  end

  # With one phase only there is no bar; the name of the phase stands in its head
  # (Pages::Projekts::PhaseHeadTitleComponent, Tobias, 05.12.2026, galerie/eine-phase).
  def self.single_phase?(projekt, admin_controls:)
    bar_phases(projekt, admin_controls: admin_controls).size == 1
  end

  # A manager sees several phases where visitors see one: the user view of the admin bar shows
  # the page as a visitor gets it, without the bar and with the name in the head
  # (_phase_with_head, Pages::Projekts::PhaseHeadTitleComponent with copy: true).
  def self.single_phase_for_visitors?(projekt)
    bar_phases(projekt, admin_controls: true).count do |phase|
      Pages::Projekts::FooterPhaseTabComponent.visible_to_visitors?(phase)
    end == 1
  end

  def render?
    projekt_phases.size != 1
  end

  private

    def admin_controls?
      helpers.show_admin_controls_for_projekt?(projekt)
    end

    def projekt_phases
      @projekt_phases ||= self.class.bar_phases(projekt, admin_controls: admin_controls?)
    end

    # The phases for the list of all phases: what runs first, then what comes, then what is over.
    def phase_groups
      grouped = projekt_phases.group_by(&:time_state)

      STATES.filter_map { |state| [state, grouped[state]] if grouped[state].present? }
    end

    def selected?(phase)
      phase.id == params[:projekt_phase_id].to_i
    end

    # The user view of the admin bar leaves out what visitors do not see.
    def hidden_from_visitors?(phases)
      Array(phases).none? { |phase| Pages::Projekts::FooterPhaseTabComponent.visible_to_visitors?(phase) }
    end

    def visitor_count
      @visitor_count ||= projekt_phases.count { |phase| Pages::Projekts::FooterPhaseTabComponent.visible_to_visitors?(phase) }
    end

    def phase_page_path(phase)
      page_path(projekt.page.slug, projekt_phase_id: phase.id, anchor: "projekt-footer")
    end
end
