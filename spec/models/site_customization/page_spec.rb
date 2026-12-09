require "rails_helper"

describe SiteCustomization::Page do
  def create_landing_page(slug, status: "published")
    SiteCustomization::Page.create!(title: "Mobilität", slug: slug, status: status, landing: true)
  end

  describe "#destroy" do
    let(:landing_page) do
      SiteCustomization::Page.create!(title: "Landing", slug: "landing", status: "published", landing: true)
    end

    it "unassigns visible and hidden projekts that use it as landing page" do
      visible_projekt = create(:projekt, landing_page: landing_page)
      hidden_projekt = create(:projekt, landing_page: landing_page)
      hidden_projekt.update_column(:hidden_at, Time.current)

      landing_page.destroy!

      expect(Projekt.with_hidden.find(visible_projekt.id).landing_page_id).to be nil
      expect(Projekt.with_hidden.find(hidden_projekt.id).landing_page_id).to be nil
    end

    it "removes the menu items and manager assignments of the landing page, but keeps the managers" do
      manager = LandingPageManager.create!(user: create(:user))
      LandingPageManagerAssignment.create!(page: landing_page, landing_page_manager: manager)
      NavbarItem.create!(kind: "external", external_url: "https://example.org", custom_title: "Link",
                         landing_page: landing_page)

      landing_page.destroy!

      expect(NavbarItem.for_landing_page(landing_page.id)).to be_empty
      expect(LandingPageManagerAssignment.where(page_id: landing_page.id)).to be_empty
      expect(LandingPageManager.exists?(manager.id)).to be true
    end
  end

  describe "status" do
    it "keeps landing pages and footer pages as drafts" do
      footer_page = SiteCustomization::Page.footer_pages.find_by!(footer_key: "impressum")

      footer_page.update!(status: "draft")

      expect(create_landing_page("mobil", status: "draft").reload.status).to eq "draft"
      expect(footer_page.reload.status).to eq "draft"
    end

    it "publishes a projekt page whatever status is saved" do
      page = create(:projekt).page

      page.update!(status: "draft")

      expect(page.reload.status).to eq "published"
    end

    it "sets the publishing time when a page is published" do
      page = create_landing_page("mobil", status: "draft")

      travel_to(Time.zone.local(2026, 11, 2, 10, 0)) { page.update!(status: "published") }

      expect(page.reload.published_at).to eq Time.zone.local(2026, 11, 2, 10, 0)
    end
  end

  describe "slug" do
    it "is unique without regard to capital letters" do
      create_landing_page("mobil")

      page = SiteCustomization::Page.new(title: "Andere", slug: "Mobil", status: "draft", landing: true)

      expect(page).not_to be_valid
    end

    it "takes only letters, digits, hyphens and underscores" do
      expect(SiteCustomization::Page.new(title: "A", slug: "rad-weg_2026", status: "draft", landing: true)).to be_valid
      expect(SiteCustomization::Page.new(title: "A", slug: "rad weg", status: "draft", landing: true)).not_to be_valid
      expect(SiteCustomization::Page.new(title: "A", slug: "rad/weg", status: "draft", landing: true)).not_to be_valid
    end
  end

  describe ".order_landing_pages" do
    it "numbers the pages in the given order, starting at 1" do
      first = create_landing_page("mobil")
      second = create_landing_page("klima")

      SiteCustomization::Page.order_landing_pages([second.id, first.id])

      expect(second.reload.landing_nav_position).to eq 1
      expect(first.reload.landing_nav_position).to eq 2
    end
  end
end
