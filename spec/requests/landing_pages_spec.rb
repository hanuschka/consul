require "rails_helper"

describe "Landing pages", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def create_landing_page(slug, status: "published")
    SiteCustomization::Page.create!(title: "Mobilität", slug: slug, status: status, landing: true)
  end

  def landing_page_manager(*pages, manage_all: false)
    user = create(:user)
    manager = LandingPageManager.create!(user: user, manage_all_landing_pages: manage_all)
    pages.each { |page| LandingPageManagerAssignment.create!(page: page, landing_page_manager: manager) }
    user
  end

  describe "the page under its slug" do
    it "is shown when published" do
      create_landing_page("mobil")

      get page_path("mobil")

      expect(response).to have_http_status(:ok)
    end

    it "names itself in the title of the page" do
      create_landing_page("mobil")

      get page_path("mobil")

      expect(Nokogiri::HTML(response.body).at_css("title").text).to start_with("Mobilität")
    end

    it "is not found as a draft for visitors" do
      create_landing_page("mobil", status: "draft")

      get page_path("mobil")

      expect(response).to have_http_status(:not_found)
    end

    it "is not found as a draft for managers of other landing pages" do
      create_landing_page("mobil", status: "draft")
      login_as(landing_page_manager(create_landing_page("andere")))

      get page_path("mobil")

      expect(response).to have_http_status(:not_found)
    end

    it "is shown as a draft to administrators, its managers and managers of all landing pages" do
      page = create_landing_page("mobil", status: "draft")

      [create(:administrator).user,
       landing_page_manager(page),
       landing_page_manager(manage_all: true)].each do |user|
        login_as(user)

        get page_path("mobil")

        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "the projekts under the slug" do
    it "lists only the projekts assigned to the landing page" do
      page = create_landing_page("mobil")
      assigned = create(:projekt, name: "Radweg Nord", landing_page: page)
      other = create(:projekt, name: "Stadtpark")

      get landing_page_projekts_path("mobil", order: "index_order_all")

      expect(response.body).to include(assigned.page.title)
      expect(response.body).not_to include(other.page.title)
    end

    it "is shown for a draft to its managers" do
      page = create_landing_page("mobil", status: "draft")
      login_as(landing_page_manager(page))

      get landing_page_projekts_path("mobil")

      expect(response).to have_http_status(:ok)
    end
  end

  describe "the overviews under the slug" do
    let(:overviews) { %w[projekts events proposals polls investments] }

    before do
      set_setting("extended_feature.general.enable_projekt_events_page", "active")
      set_setting("extended_feature.general.enable_investments_overview", "active")
    end

    it "are not found for an unknown slug" do
      overviews.each do |overview|
        expect { get "/unbekannt/#{overview}" }.to raise_error(ActionController::RoutingError)
      end
    end

    it "are not found for a draft for visitors" do
      create_landing_page("mobil", status: "draft")

      overviews.each do |overview|
        expect { get "/mobil/#{overview}" }.to raise_error(ActionController::RoutingError)
      end
    end

    it "are not found for a page that is not a landing page" do
      footer_page = SiteCustomization::Page.footer_pages.find_by!(footer_key: "impressum")

      expect { get "/#{footer_page.slug}/projekts" }.to raise_error(ActionController::RoutingError)
    end
  end

  describe "links to single items under a slug" do
    it "redirect to the item's own address, whatever the slug" do
      get "/unbekannt/projekts/12"
      expect(response).to redirect_to("/12")

      get "/unbekannt/polls/3"
      expect(response).to redirect_to("/polls/3")

      get "/unbekannt/proposals/4"
      expect(response).to redirect_to("/proposals/4")

      get "/unbekannt/budgets/5/investments/6"
      expect(response).to redirect_to("/budgets/5/investments/6")
    end
  end

  describe "the information card" do
    it "stands once, in the sidebar, which a phone shows below the main column" do
      page = create_landing_page("mobil")
      create(:site_customization_content_block,
             name: "custom", key: "landing_page_sidebar_#{page.id}",
             locale: SiteCustomization::ContentBlock.canonical_locale, body: "<p>Rathaus, Zimmer 12</p>")

      get page_path("mobil")

      html = Capybara.string(response.body)

      expect(html).to have_css("aside.home-sidebar .sidebar-card", text: "Rathaus, Zimmer 12", count: 1)
      expect(html).not_to have_css(".main-column .sidebar-card")
      expect(response.body).not_to include("landing_page_#{page.id}_sidebar")
    end
  end
end
