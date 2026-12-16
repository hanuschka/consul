class ContentCard::EventsComponent < ApplicationComponent
  include ContentCard::MoreLink

  delegate :current_user, to: :helpers

  def initialize(content_card, custom_page: nil)
    @content_card = content_card
    @limit = @content_card.settings["limit"].to_i
    @custom_page = custom_page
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
        ContentCard::Items.new(@content_card, custom_page: @custom_page, user: helpers.listing_user)
                          .first(@limit)
    end
end
