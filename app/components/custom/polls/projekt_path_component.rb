# The project a poll belongs to and its course: which phase is past, that the vote runs
# now, and what follows. Status and dates come from the phase list of the project page.
class Polls::ProjektPathComponent < Pages::Projekts::SidebarPhasesComponent
  delegate :page_path, :polymorphic_path, :current_user, to: :helpers
  attr_reader :current_phase, :part

  # part: :projekt shows only the project, :path only its course; without it both.
  def initialize(projekt, current_phase:, part: nil)
    super(projekt)
    @current_phase = current_phase
    @part = part
  end

  def projekt_part?
    part != :path
  end

  def path_part?
    part != :projekt
  end

  def render?
    projekt.page.present? && projekt.visible_for?(current_user)
  end

  # The project page can hide its phase list; then the poll does not show it either.
  def show_phases?
    phases.size > 1 && projekt_feature?(projekt, "sidebar.show_phases_in_projekt_page_sidebar")
  end

  def thumb_path
    image = projekt.image
    return if image.blank? || !image.attachment.attached?

    polymorphic_path(image.variant(:thumb2))
  end

  def status_class_for(phase)
    phase == current_phase ? "-current" : phase_status_class(phase)
  end

  def phase_link(phase)
    page_path(projekt.page.slug, projekt_phase_id: phase.id, anchor: "projekt-footer")
  end
end
