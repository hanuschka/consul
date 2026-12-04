# frozen_string_literal: true

class Projekts::ListItemComponent < ApplicationComponent
  PHASE_KINDS_SHOWN = 3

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
      title_heading_level: @title_heading_level
    }
  end

  def sorted_tags
    @sorted_tags ||= projekt.tags.sort_by { |tag| [tag.name.to_s, tag.id] }
  end

  def active_and_visible_projekt_phases
    @active_and_visible_projekt_phases ||= projekt.active_and_visible_projekt_phases
  end

  # What runs in the project, every kind of phase once: five polls are one mark. A kind
  # carries the name its phases were given as long as they agree on one, else its own.
  def phase_kinds
    @phase_kinds ||= active_and_visible_projekt_phases.group_by(&:class).map do |_kind, phases|
      names = phases.map(&:title).uniq

      { name: names.one? ? names.first : phases.first.model_name.human, icon: phase_icon_class(phases.first) }
    end
  end

  def shown_phase_kinds
    phase_kinds.first(PHASE_KINDS_SHOWN)
  end

  def more_phase_kinds
    phase_kinds.drop(PHASE_KINDS_SHOWN)
  end

  # A project that takes part elsewhere names no phases: they are not what the card leads to.
  def show_phase_kinds?
    phase_kinds.any? && !external?
  end

  def date_formated
    base_formated_date = helpers.format_date_range(projekt.total_duration_start, projekt.total_duration_end)

    base_formated_date.presence || t("custom.projekts.list_item.ongoing")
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
