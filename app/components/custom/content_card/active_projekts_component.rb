class ContentCard::ActiveProjektsComponent < ApplicationComponent
  include ContentCard::MoreLink

  delegate :current_user, to: :helpers

  def initialize(content_card, custom_page: nil)
    @content_card = content_card
    @limit = @content_card.settings["limit"].to_i
    @custom_page = custom_page
  end

  def render?
    active_projekts.any?
  end

  private

    def more_url
      overview_url("projekts", order: "index_order_all")
    end

    def active_projekts
      @active_projekts ||=
        ContentCard::Items.new(@content_card, custom_page: @custom_page, user: helpers.listing_user)
                          .first(@limit)
    end
end
