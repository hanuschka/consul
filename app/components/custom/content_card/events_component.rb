class ContentCard::EventsComponent < ApplicationComponent
  include ContentCard::MoreLink

  delegate :current_user, to: :helpers

  def initialize(content_card, custom_page: nil)
    @content_card = content_card
    @limit = @content_card.settings["limit"].to_i
    @custom_page = custom_page

    @original_events =
      if custom_page.present?

        ProjektEvent
          .joins(:projekt_phase)
          .where(projekt_phases: {
            active: true,
            projekt_id: custom_page.landing_projekts.activated.ids
          })
      else
        ProjektEvent.with_active_projekt
                    .with_phase_feature("general.show_on_home_page")
      end
  end

  def render?
    events.any?
  end

  private

    # The list of all events is a page of its own that a platform can switch off.
    def more_url
      return if Setting["extended_feature.general.enable_projekt_events_page"].blank?

      overview_url("events")
    end

    def events
      @events ||=
        @original_events
          .includes(:projekt_phase, :translations)
          .sort_by_incoming
          .first(@limit)
    end
end
