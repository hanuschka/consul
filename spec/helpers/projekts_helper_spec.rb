require "rails_helper"

describe ProjektsHelper do
  describe "#breadcrumbs_links" do
    let(:projekt) { create(:projekt) }

    before { helper.singleton_class.define_method(:current_user) { nil } }

    it "is a navigation landmark on a page" do
      html = Capybara.string(helper.breadcrumbs_links(projekt, ">", false))

      expect(html).to have_css("nav.custom-breadcrumbs[aria-label] ol.breadcrumbs-list")
    end

    it "is no landmark inside a card, so a list carries not one navigation per card" do
      html = Capybara.string(helper.breadcrumbs_links(projekt, ">", false, landmark: false))

      expect(html).to have_css("div.custom-breadcrumbs ol.breadcrumbs-list")
      expect(html).not_to have_css("nav")
    end
  end
end
