require "rails_helper"

# What the pages of the citizens need in their markup to sit right on a phone: the styles
# hang on these classes (custom_new_design).
describe "Markup the phone layout relies on", type: :request do
  def page
    Nokogiri::HTML(response.body)
  end

  describe "the page of the notifications" do
    before { sign_in(create(:user)) }

    it "stands in the frame of a page, unread and read alike" do
      [notifications_path, read_notifications_path].each do |path|
        get path

        expect(response).to have_http_status(:ok)
        expect(page.css("main.user-page.dt-notifications-page h1").size).to eq(1), path
      end
    end
  end

  describe "the card of an offer" do
    before do
      Setting["process.offers"] = "active"
      create(:offer, title: "Lesecafé")
    end

    it "ends in the line that leads on, not in a button" do
      get offers_path

      expect(response).to have_http_status(:ok)

      line = page.at_css("li.resource-item .resource-item--footer-section a.dt-card-go")

      expect(line.at_css("span").text.strip).to eq(I18n.t("custom.offers.index.to_offer"))
      expect(line.at_css("i.fa-arrow-right")).to be_present
      expect(line["aria-hidden"]).to eq("true")
      expect(line["tabindex"]).to eq("-1")
      expect(page.css("li.resource-item .button.-grey")).to be_empty
    end
  end

  describe "the overview of the projects" do
    it "offers sharing in the quiet look of the detail pages" do
      get projekts_path

      expect(response).to have_http_status(:ok)

      share = page.at_css(".projekt-mobile-share-buttons.dt-share-row .dt-detail-share")
      title = share.at_css("h2.dt-detail-share--title").text.strip

      expect(title).to eq(I18n.t("custom.pages.social_share.share"))
      expect(share.css(".social-share-button .ssb-icon").size).to eq(7)
    end
  end
end
