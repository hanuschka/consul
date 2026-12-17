class Projekts::SerializeForOverview < ApplicationService
  def initialize(projekt)
    @projekt = projekt
  end

  def call
    base = @projekt.as_json(
      only: [
        :id,
        :name,
        :total_duration_start,
        :total_duration_end,
        :level,
        :order_number,
        :published_at
      ],
      include: {
        page: { only: [:title, :subtitle, :slug, :status, :published_at, :created_at, :updated_at] },
        map_location: { only: [:latitude, :longitude] }
      }
    )

    base[:activated] = @projekt.activated?
    base[:page_published] = @projekt.page.status == "published"
    base[:show_in_overview_page] = @projekt.feature?("general.show_in_overview_page")
    base[:mark_as_underway] = @projekt.feature?("general.consider_underway")
    base[:has_hard_individual_groups] = @projekt.hard_individual_group_values.any?
    base[:in_individual_list] = @projekt.feature?("general.show_in_individual_list")

    if @projekt.map_location.present?
      base.merge!(serialize_map_location)
    end

    if @projekt.projekt_phases.present?
      base.merge!(serialize_phases)
    end

    # The project collection only knows the UN goals. An empty list also takes
    # back the ones sent before the municipality switched to its own goals.
    if SDG.own_goals?
      base[:sdg_codes] = []
    elsif @projekt.related_sdgs.present?
      base.merge!({ sdg_codes: @projekt.sdg_goals.map(&:code).sort })
    end

    if @projekt.tags.present?
      base.merge!({ tags: @projekt.tags.map(&:name) })
    end

    if @projekt.image.present?
      base.merge!(serialize_images)
    end

    base
  end

  def serialize_images
    {
      image_ai_generated: @projekt.image.ai_generated,
      image_url: Rails.application.routes.url_helpers.polymorphic_url(
        @projekt.image.attachment_variant(
          resize_to_fill: [298, 180],
          saver: { quality: 85 },
          format: "jpeg"
        ),
        only_path: true
      ),
      popup_image_url: Rails.application.routes.url_helpers.polymorphic_url(
        @projekt.image.attachment_variant(
          resize_to_fill: [251, 185],
          format: "jpeg",
          saver: { interlace: "JPEG", quality: 82 }
        ),
        only_path: true
      )
    }
  end

  def serialize_phases
    {
      phases: @projekt.active_and_visible_projekt_phases.map do |phase|
        {
          id: phase.id,
          title: phase.title,
          type: phase.type,
          start_date: phase.start_date,
          end_date: phase.end_date,
          active: phase.active,
          regular: ProjektPhase::SPECIAL_PROJEKT_PHASES.exclude?(phase.class.to_s),
          given_order: phase.given_order,
          frontend_visibility: phase.frontend_visibility
        }
      end
    }
  end

  def serialize_map_location
    {
      map_location: {
        latitude: @projekt.map_location.latitude,
        longitude: @projekt.map_location.longitude
      }
    }
  end

  # def projekt_current?
  #   (
  #     @projekt.total_duration_start.nil? ||
  #     @projekt.total_duration_start <= time_now
  #   ) &&
  #   (
  #     @projekt.total_duration_end.nil? ||
  #    @projekt.total_duration_end >= time_now
  #   )
  # end

  # def projekt_underway?
  #   projekt_current? && @projekt.projekt_phases.regular_phases.any?(&:current?)
  # end

  # def projekt_ongoing?
  #   projekt_current? && @projekt.projekt_phases.regular_phases.all? { |phase| !phase.current? }
  # end

  # def projekt_upcoming?
  #   return false if @projekt.total_duration_start.nil?

  #   @projekt.total_duration_start > time_now
  # end

  # def projekt_expired?
  #   return false if @projekt.total_duration_end.nil?

  #   @projekt.total_duration_end < time_now
  # end

  def time_now
    @time_now ||= Time.zone.today
  end
end
