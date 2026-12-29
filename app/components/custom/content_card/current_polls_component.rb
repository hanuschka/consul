class ContentCard::CurrentPollsComponent < ApplicationComponent
  include ContentCard::MoreLink

  delegate :current_user, to: :helpers

  def initialize(content_card, custom_page: nil)
    @content_card = content_card
    @limit = content_card.settings['limit'].to_i
    @custom_page = custom_page
  end

  def render?
    current_polls.any?
  end

  private

    def more_url
      overview_url("polls")
    end

    def current_polls
      @current_polls ||=
        ContentCard::Items.new(@content_card, custom_page: @custom_page, user: helpers.listing_user).to_a
    end
end
