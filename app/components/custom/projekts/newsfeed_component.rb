# frozen_string_literal: true

# The newsfeed of a phase in the new design (Tobias, 09.12.2026,
# galerie/livestream-newsfeed): a ready-made window of the service rss.app. How the news in
# it look is set at rss.app, so the window gets no frame of ours. Where the instance asks
# for consent before foreign content (two-click solution), the same field as for an iframe
# stands first, and nothing is asked of rss.app before the click (custom/dt_newsfeed.js).
# Without that setting the feed loads at once. A phase without a feed shows the card of an
# empty list.
#
#   render Projekts::NewsfeedComponent.new(rss_id: @rss_id, rss_type: @rss_type)
class Projekts::NewsfeedComponent < ApplicationComponent
  # The windows rss.app offers; each has an element and a script of its own.
  TYPES = %w[wall list feed carousel ticker magazine].freeze
  HOST = "rss.app"

  def initialize(rss_id:, rss_type:)
    @rss_id = rss_id.to_s.strip
    @rss_type = rss_type.to_s.strip
  end

  private

    def configured?
      @rss_id.present? && TYPES.include?(@rss_type)
    end

    def two_click?
      Setting["extended_feature.gdpr.two_click_iframe_solution"].present?
    end

    def widget
      content_tag("rssapp-#{@rss_type}", "", id: @rss_id)
    end

    def script_url
      "https://widget.rss.app/v1/#{@rss_type}.js"
    end

    # "Mehr dazu in der Datenschutzerklärung.", the name of the page as a link.
    def privacy
      before, after = t("shared.two_click_iframes.privacy").split("%{link}", 2)

      safe_join([before, link_to(t("shared.two_click_iframes.privacy_link"), "/privacy"), after])
    end
end
