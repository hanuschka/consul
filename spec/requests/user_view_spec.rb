require "rails_helper"

# The "Nutzeransicht" of the admin bar shows a page as a citizen sees it (Tobias, 05.12.2026).
# What only staff rights show carries js-studio-hide-on-preview; what a citizen sees in its place
# js-studio-show-on-preview.
describe "What the user view of the admin bar leaves out", type: :request do
  let(:admin) { create(:administrator).user }

  def page
    Nokogiri::HTML(response.body)
  end

  def hidden_in_user_view?(node)
    node.ancestors.any? { |parent| parent["class"].to_s.split.include?("js-studio-hide-on-preview") } ||
      node["class"].to_s.split.include?("js-studio-hide-on-preview")
  end

  describe "offers" do
    let(:offer) { create(:offer, title: "Lesecafé") }

    before do
      allow(Setting).to receive(:[]).and_call_original
      allow(Setting).to receive(:[]).with("process.offers").and_return(true)
    end

    it "hides adding and editing where only the rights of the administrator allow them" do
      login_as(admin)

      get offers_path

      add = page.css("main a[href='#{new_offer_path}']")
      expect(add).not_to be_empty
      expect(add).to all(satisfy { |link| hidden_in_user_view?(link) })

      get offer_path(offer)

      own = page.at_css(".dt-detail-own")
      expect(own).to be_present
      expect(hidden_in_user_view?(own)).to be true
    end

    it "keeps adding and editing for an administrator who also is a provider" do
      provider = create(:offer_provider)
      Offer::ProviderUser.create!(offer_provider_id: provider.id, user_id: admin.id)
      offer.update!(provider_id: provider.id)
      login_as(admin)

      get offers_path

      expect(page.css("main a[href='#{new_offer_path}']")).to all(satisfy { |link| !hidden_in_user_view?(link) })

      get offer_path(offer)

      expect(hidden_in_user_view?(page.at_css(".dt-detail-own"))).to be false
    end
  end

  describe "the profile of another person" do
    let(:person) { create(:user, :verified, username: "Berta Beispiel") }

    before { login_as(admin) }

    it "shows the administrator the private activity, the user view the card a citizen sees" do
      person.update_columns(public_activity: false)

      get user_path(person)

      activity = page.at_css(".new-public-activity")
      private_text = I18n.t("users.show.private_activity")
      staff_part = activity.at_css(".js-studio-hide-on-preview")
      citizen_part = activity.at_css(".js-studio-show-on-preview")

      expect(staff_part).to be_present
      expect(staff_part.text).not_to include(private_text)
      expect(citizen_part.text.squish).to include(private_text)
    end

    it "shows public activity once, the same in both views" do
      person.update_columns(public_activity: true)

      get user_path(person)

      activity = page.at_css(".new-public-activity")
      expect(activity.css(".js-studio-hide-on-preview, .js-studio-show-on-preview")).to be_empty
    end

    it "hides the e-mail address in the user view" do
      get user_path(person)

      email = page.at_css(".users-profile-banner--contact .-email")
      expect(email.text).to include(person.email)
      expect(hidden_in_user_view?(email)).to be true
    end
  end
end
