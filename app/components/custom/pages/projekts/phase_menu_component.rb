class Pages::Projekts::PhaseMenuComponent < ApplicationComponent
  attr_reader :phase

  # What a manager of the project does with one phase of the phase bar, as a menu behind the
  # button on its tab: hide or show it, make it the phase the page opens with, notify, edit,
  # move, delete (Tobias, 05.12.2026: the bar stays one line). The script is
  # App.Studio.Projekt.PhasesTabs; the user view of the studio hides button and menu.
  def initialize(phase, default_projekt_phase)
    @phase = phase
    @default_projekt_phase = default_projekt_phase
  end

  def self.button_id(phase)
    "phase-menu-button-#{phase.id}"
  end

  def self.menu_id(phase)
    "phase-menu-#{phase.id}"
  end

  private

    def default?
      @default_projekt_phase == phase
    end

    def visibility_label(active)
      t("custom.studio.toggle_phase_visibility.#{active ? "hide_title" : "show_title"}")
    end

    def default_label(default)
      t("custom.studio.toggle_default_phase.#{default ? "unset_default_title" : "make_default_title"}")
    end

    def notifications?
      [ProjektPhase::ArgumentPhase, ProjektPhase::QuestionPhase].include?(phase.class)
    end

    def edit_path
      action = phase.admin_nav_bar_items.first || "general_settings"
      helpers.send("#{action}_adm_projekts_phase_path", phase)
    end

    def deletable?
      phase.safe_to_destroy?
    end
end
