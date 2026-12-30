class Pages::Projekts::PhaseHeadTitleComponent < Pages::Projekts::FooterPhaseTabComponent
  # The name of the only phase of a project page as the first line of its head: there is no
  # phase bar then (Tobias, 05.12.2026, galerie/eine-phase). Sign, name and number of
  # contributions come from the tab (Pages::Projekts::FooterPhaseTabComponent). In the studio
  # "add phase" stands before the name and the button of the menu of the phase after it; the
  # menu finds the phase through the id of the tab (App.Studio.Projekt.PhasesTabs).
  # copy: the same name for the user view of the admin bar while the bar of tabs is still on
  # the page (FooterPhasesComponent.single_phase_for_visitors?): shown in the user view only,
  # without the ids and hooks of the tab, which the tab in the bar keeps.
  def initialize(phase, default_projekt_phase, copy: false, **)
    super(phase, default_projekt_phase, **)
    @copy = copy
  end
end
