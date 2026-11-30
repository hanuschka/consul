require "rails_helper"

describe "Adm landing page managers", type: :request do
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:page) { SiteCustomization::Page.create!(title: "Mobilität", slug: "mobil", status: "draft", landing: true) }
  let(:manager) { LandingPageManager.create!(user: create(:user)) }

  def landing_page_manager(*pages, manage_all: false)
    user = create(:user)
    manager = LandingPageManager.create!(user: user, manage_all_landing_pages: manage_all)
    pages.each { |assigned| LandingPageManagerAssignment.create!(page: assigned, landing_page_manager: manager) }
    user
  end

  describe "managing all landing pages" do
    it "is switched on and off by administrators and managers of all pages" do
      [create(:administrator).user, landing_page_manager(manage_all: true)].each do |user|
        login_as(user)

        patch toggle_manage_all_landing_pages_adm_landing_pages_manager_path(manager), headers: turbo_stream
        expect(manager.reload.manage_all_landing_pages).to be true

        patch toggle_manage_all_landing_pages_adm_landing_pages_manager_path(manager), headers: turbo_stream
        expect(manager.reload.manage_all_landing_pages).to be false
      end
    end

    it "is refused to a manager of single pages" do
      login_as(landing_page_manager(page))

      patch toggle_manage_all_landing_pages_adm_landing_pages_manager_path(manager), headers: turbo_stream

      expect(manager.reload.manage_all_landing_pages).to be false
      expect(response).to redirect_to(adm_landing_pages_root_path)
    end
  end

  describe "removing a manager" do
    it "removes the role and its page assignments for an administrator" do
      LandingPageManagerAssignment.create!(page: page, landing_page_manager: manager)
      login_as(create(:administrator).user)

      delete adm_landing_pages_manager_path(manager), headers: turbo_stream

      expect(LandingPageManager.exists?(manager.id)).to be false
      expect(LandingPageManagerAssignment.where(page: page)).to be_empty
      expect(manager.user.reload.landing_page_manager?).to be false
    end

    it "is refused to a manager of single pages" do
      login_as(landing_page_manager(page))

      delete adm_landing_pages_manager_path(manager), headers: turbo_stream

      expect(LandingPageManager.exists?(manager.id)).to be true
      expect(response).to redirect_to(adm_landing_pages_root_path)
    end
  end
end
