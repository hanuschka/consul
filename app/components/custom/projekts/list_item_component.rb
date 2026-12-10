# frozen_string_literal: true

class Projekts::ListItemComponent < ApplicationComponent
  # How many phases a row names before it counts the rest.
  ROW_PHASES_LIMIT = 3

  attr_reader :projekt

  delegate :projekt_option, to: :helpers

  def initialize(projekt:, title_heading_level: 3)
    @projekt = projekt
    @title_heading_level = title_heading_level
  end

  def component_attributes
    {
      resource: projekt,
      title: projekt.page.title,
      description: strip_tags(projekt.page.subtitle),
      url: projekt_url,
      url_target: link_target,
      title_heading_level: @title_heading_level,
      header_in_row: false
    }
  end

  def sorted_tags
    @sorted_tags ||= projekt.tags.sort_by { |tag| [tag.name.to_s, tag.id] }
  end

  def active_and_visible_projekt_phases
    @active_and_visible_projekt_phases ||= projekt.active_and_visible_projekt_phases
  end

  # A project that takes part elsewhere names no phases: they are not what the card leads to.
  def show_phases?
    active_and_visible_projekt_phases.any? && !external?
  end

  # One row for each phase that runs, straight to where it runs.
  def phase_row(phase)
    ResourcePage::RowComponent.new(
      text: phase.title,
      icon: "fas #{phase_icon_class(phase)}",
      url: phase_url(phase),
      suffix: " #{t("custom.projekts.list_item.in_projekt", title: projekt.page.title)}"
    )
  end

  # A row of the list names the phases as small marks: the first ones by name, the rest as a
  # number that leads to the project.
  def row_phases
    active_and_visible_projekt_phases.first(ROW_PHASES_LIMIT)
  end

  def more_phases_count
    active_and_visible_projekt_phases.size - row_phases.size
  end

  def in_projekt_text
    t("custom.projekts.list_item.in_projekt", title: projekt.page.title)
  end

  # A voting phase opens its poll, as the card always did; every other phase its tab on the
  # project page.
  def phase_url(phase)
    return poll_path(phase.poll) if phase.is_a?(ProjektPhase::VotingPhase) && phase.poll.present?

    phase.url
  end

  def date_formated
    base_formated_date = helpers.format_date_range(projekt.total_duration_start, projekt.total_duration_end)

    base_formated_date.presence || t("custom.projekts.list_item.ongoing")
  end

  # The same for the status line of a row, a past end as a short date.
  def row_date
    helpers.format_date_range(projekt.total_duration_start, projekt.total_duration_end,
                              date_format: :date_only).presence || t("custom.projekts.list_item.ongoing")
  end

  def phase_icon_class(phase)
    helpers.phase_icon_class(phase)
  end

  def projekt_url
    external_participation_link.presence || projekt.page.url
  end

  def link_target
    "_blank" if external?
  end

  def external?
    external_participation_link.present?
  end

  private

    def external_participation_link
      projekt_option(projekt, "general.external_participation_link")
    end
end
