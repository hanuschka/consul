# frozen_string_literal: true

# The table of the projects: Projekt, Schlagworte, Stand, Läuft bis and the phases that run
# now (Läuft gerade). On a phone the state stands right of the title.
class Projekts::TableComponent < Resources::List::TableComponent
  PHASES_SHOWN = 2

  delegate :projekt_option, to: :helpers

  def columns
    @columns ||= [
      column(:title, t("custom.list_views.columns.projekt")),
      (column(:tags, t("custom.list_views.columns.tags"), phone: :meta) if any_tags?),
      column(:state, t("custom.list_views.columns.state"), phone: :value),
      column(:ends, t("custom.list_views.columns.ends"), phone: :meta),
      (column(:running, t("custom.list_views.columns.running")) if any_running?)
    ].compact
  end

  def default_caption
    t("custom.list_views.captions.projekts")
  end

  def title(projekt)
    projekt.page.title
  end

  # A project that takes part elsewhere leads there, in a new tab, as its tile does.
  def url(projekt)
    external_link(projekt).presence || projekt.page.url
  end

  def title_link_options(projekt)
    options = { data: { turbolinks: false } }
    options[:target] = "_blank" if external_link(projekt).present?
    options
  end

  def cell_tags(projekt)
    names = projekt.tags.map(&:name).compact_blank.sort
    return if names.empty?

    text = names.first(TOPICS_SHOWN).join(", ")
    text += " +#{names.size - TOPICS_SHOWN}" if names.size > TOPICS_SHOWN
    quiet(text)
  end

  def cell_state(projekt)
    if projekt.expired?
      status(t("custom.list_views.states.ended"), :grey)
    elsif projekt.current?
      status(t("custom.list_views.states.running"), :green)
    else
      status(t("custom.list_views.states.upcoming"), :orange)
    end
  end

  def cell_ends(projekt)
    end_date = projekt.total_duration_end
    return quiet(t("custom.projekts.list_item.ongoing")) if end_date.blank?

    quiet(l(end_date.to_date, format: :date_only))
  end

  # The phases that run now, each a link to where it runs; the rest as "+ n".
  def cell_running(projekt)
    phases = running_phases(projekt)
    return if phases.empty?

    links = phases.first(PHASES_SHOWN).map do |phase|
      link_to(phase.title, phase_url(phase), class: "resources-table--link")
    end
    rest = phases.size - PHASES_SHOWN
    links << tag.span("+ #{rest}", class: "resources-table--quiet") if rest.positive?
    tag.span(safe_join(links, ", "), class: "resources-table--quiet")
  end

  private

    def running_phases(projekt)
      return [] if external_link(projekt).present?

      projekt.active_and_visible_projekt_phases.select { |phase| running?(phase) }
    end

    # Begun and not over: the phases of a project that has ended stay away.
    def running?(phase)
      !phase.expired? && (phase.start_date.blank? || phase.start_date <= Time.zone.today)
    end

    def phase_url(phase)
      return helpers.poll_path(phase.poll) if phase.is_a?(ProjektPhase::VotingPhase) && phase.poll.present?

      phase.url
    end

    def external_link(projekt)
      projekt_option(projekt, "general.external_participation_link")
    end

    def any_tags?
      resources.any? { |projekt| projekt.tags.any? }
    end

    def any_running?
      resources.any? { |projekt| running_phases(projekt).any? }
    end
end
