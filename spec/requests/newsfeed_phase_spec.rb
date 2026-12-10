require "rails_helper"

# The newsfeed of a phase in the new design (galerie/livestream-newsfeed, 09.12.2026): the
# window of rss.app, behind the consent where the instance asks for it.
describe "The newsfeed of a phase", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::NewsfeedPhase", active: true,
                                   start_date: 1.day.ago, end_date: Date.new(2099, 2, 28))
  end
  let(:path) { page_path(projekt.page.slug, projekt_phase_id: phase.id) }

  def feed(id:, type:)
    phase.settings.find_by!(key: "option.general.newsfeed_id").update!(value: id)
    phase.settings.find_by!(key: "option.general.newsfeed_type").update!(value: type)
  end

  def consent_text(key, **options)
    I18n.t("shared.two_click_iframes.#{key}", **options)
  end

  def phase_page
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  describe "where the instance asks for consent before foreign content" do
    before { Setting["extended_feature.gdpr.two_click_iframe_solution"] = true }

    it "asks first and takes nothing from rss.app" do
      feed(id: "AbC123", type: "wall")

      box = phase_page.find(".dt-newsfeed.js-dt-newsfeed[data-rss-id='AbC123'][data-rss-type='wall']")
      field = box.find(".iframe-explainer.iframe-consent.js-dt-newsfeed-consent")

      expect(field).to have_css(".iframe-consent-title", exact_text: consent_text(:title, host: "rss.app"))
      expect(field).not_to have_css(".iframe-consent-icon, .fa-globe")
      expect(field).to have_css(".iframe-explainer-text", text: consent_text(:text, host: "rss.app"))
      expect(field).to have_css(".iframe-explainer-text a[href='/privacy']", exact_text: consent_text(:privacy_link))
      expect(field).to have_css("button[type=button].js-dt-newsfeed-load", exact_text: consent_text(:consent_button))
      expect(box).to have_css(".js-dt-newsfeed-feed[role=region][tabindex='-1'][hidden]", visible: :all)
      expect(response.body).not_to include("widget.rss.app", "<rssapp-")
    end
  end

  describe "without that setting" do
    before { Setting["extended_feature.gdpr.two_click_iframe_solution"] = nil }

    it "loads the feed at once, as before" do
      feed(id: "AbC123", type: "magazine")

      box = phase_page.find(".dt-newsfeed", visible: :all)

      expect(box).to have_css("rssapp-magazine#AbC123", visible: :all)
      expect(box).to have_css("script[src='https://widget.rss.app/v1/magazine.js'][async]", visible: :all)
      expect(box).not_to have_css(".iframe-consent", visible: :all)
    end

    it "says in the card of an empty list that there is no feed yet" do
      body = phase_page

      expect(body).to have_css(".list-empty .list-empty--title", exact_text: I18n.t("custom.projekts.newsfeed.empty"))
      expect(response.body).not_to include("widget.rss.app")
    end

    it "takes no kind of window it does not know" do
      feed(id: "AbC123", type: "wall onload=alert(1)")

      body = phase_page

      expect(body).to have_css(".list-empty")
      expect(response.body).not_to include("widget.rss.app", "onload=alert")
    end
  end
end
