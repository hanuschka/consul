class Pages::Projekts::PhaseHeadTitleComponent < Pages::Projekts::FooterPhaseTabComponent
  # The name of the only phase of a project page as the first line of its head: there is no
  # phase bar then (Tobias, 05.12.2026, galerie/eine-phase). Sign, name and number of
  # contributions come from the tab (Pages::Projekts::FooterPhaseTabComponent). In the studio
  # "add phase" stands before the name and the button of the menu of the phase after it; the
  # menu finds the phase through the id of the tab (App.Studio.Projekt.PhasesTabs).
end
