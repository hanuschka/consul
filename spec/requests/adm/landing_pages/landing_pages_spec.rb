require "rails_helper"

describe "Adm landing pages", type: :request do
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:page) { create_landing_page("mobil") }
  let(:other_page) { create_landing_page("klima") }

  def create_landing_page(slug, status: "draft")
    SiteCustomization::Page.create!(title: "Mobilität", slug: slug, status: status, landing: true)
  end

  def landing_page_manager(*pages, manage_all: false)
    user = create(:user)
    manager = LandingPageManager.create!(user: user, manage_all_landing_pages: manage_all)
    pages.each { |assigned| LandingPageManagerAssignment.create!(page: assigned, landing_page_manager: manager) }
    user
  end

  describe "access to the section" do
    it "sends a citizen back to the section's start page, which sends them back again" do
      login_as(create(:user))

      get adm_landing_pages_root_path

      expect(response).to redirect_to(adm_landing_pages_root_path)
    end
  end

  describe "creating a landing page" do
    let(:params) { { site_customization_page: { title: "Mobilität", slug: "mobil", status: "published" } } }

    it "creates a draft and opens it for editing, for administrators and managers of all pages" do
      [create(:administrator).user, landing_page_manager(manage_all: true)].each_with_index do |user, index|
        login_as(user)

        post adm_landing_pages_landing_pages_path,
             params: { site_customization_page: { title: "Mobilität", slug: "mobil-#{index}", status: "published" } }

        created = SiteCustomization::Page.find_by!(slug: "mobil-#{index}")
        expect(created).to be_landing
        expect(created.status).to eq "draft"
        expect(response).to redirect_to(edit_adm_landing_pages_landing_page_path(created))
      end
    end

    it "is refused to a manager of single pages" do
      login_as(landing_page_manager(other_page))

      expect { post adm_landing_pages_landing_pages_path, params: params }
        .not_to change { SiteCustomization::Page.landing.count }
      expect(response).to redirect_to(adm_landing_pages_root_path)
    end
  end

  describe "editing a landing page" do
    it "lets its manager change it" do
      login_as(landing_page_manager(page))

      patch adm_landing_pages_landing_page_path(page),
            params: { attribute: "slug", kind: "string", site_customization_page: { slug: "mobilitaet" } },
            headers: turbo_stream

      expect(page.reload.slug).to eq "mobilitaet"
    end

    it "lets its manager add further managers to it" do
      user = landing_page_manager(page)
      colleague = LandingPageManager.create!(user: create(:user))
      login_as(user)

      patch adm_landing_pages_landing_page_path(page),
            params: { attribute: "slug", kind: "string",
                      site_customization_page: { landing_page_manager_ids: [user.landing_page_manager.id, colleague.id] } },
            headers: turbo_stream

      expect(page.reload.landing_page_managers).to match_array [user.landing_page_manager, colleague]
    end

    it "is refused to a manager of another page" do
      login_as(landing_page_manager(other_page))

      patch adm_landing_pages_landing_page_path(page),
            params: { attribute: "slug", kind: "string", site_customization_page: { slug: "mobilitaet" } },
            headers: turbo_stream

      expect(page.reload.slug).to eq "mobil"
      expect(response).to redirect_to(adm_landing_pages_root_path)
    end

    it "publishes a page and takes it back to draft" do
      login_as(landing_page_manager(page))

      patch toggle_active_adm_landing_pages_landing_page_path(page),
            params: { site_customization_page: { status: "published" } }, headers: turbo_stream
      expect(page.reload.status).to eq "published"

      patch toggle_active_adm_landing_pages_landing_page_path(page),
            params: { site_customization_page: { status: "draft" } }, headers: turbo_stream
      expect(page.reload.status).to eq "draft"
    end

    it "takes only a hex colour for the navigation links" do
      login_as(landing_page_manager(page))

      patch update_navigation_link_color_adm_landing_pages_landing_page_path(page), params: { color: "red" }
      expect(response).to have_http_status(:unprocessable_entity)

      patch update_navigation_link_color_adm_landing_pages_landing_page_path(page), params: { color: "#1A2B3C" }
      expect(response.parsed_body).to eq("ok" => true, "color" => "#1A2B3C")
      expect(page.reload.landing_navigation_link_color).to eq "#1A2B3C"

      patch update_navigation_link_color_adm_landing_pages_landing_page_path(page), params: { color: "" }
      expect(page.reload.landing_navigation_link_color).to eq "#000000"
    end
  end

  describe "pages that are not landing pages" do
    let(:manager_of_all) { landing_page_manager(manage_all: true) }
    let(:footer_page) { SiteCustomization::Page.footer_pages.find_by!(footer_key: "impressum") }

    it "are not found for a manager of all landing pages, and the Impressum stays published" do
      footer_page.update_columns(status: "published")

      login_as(manager_of_all)
      expect { get edit_adm_landing_pages_landing_page_path(footer_page) }
        .to raise_error(ActiveRecord::RecordNotFound)

      login_as(manager_of_all)
      expect do
        patch toggle_active_adm_landing_pages_landing_page_path(footer_page),
              params: { site_customization_page: { status: "draft" } }, headers: turbo_stream
      end.to raise_error(ActiveRecord::RecordNotFound)

      login_as(manager_of_all)
      expect do
        patch update_navigation_link_color_adm_landing_pages_landing_page_path(footer_page), params: { color: "#1A2B3C" }
      end.to raise_error(ActiveRecord::RecordNotFound)

      expect(footer_page.reload.status).to eq "published"
    end

    it "do not let anybody change the title or slug of a projekt page" do
      projekt_page = create(:projekt).page

      [manager_of_all, create(:administrator).user].each do |user|
        login_as(user)

        expect do
          patch adm_landing_pages_landing_page_path(projekt_page),
                params: { attribute: "slug", kind: "string",
                          site_customization_page: { slug: "umbenannt", title: "Umbenannt" } },
                headers: turbo_stream
        end.to raise_error(ActiveRecord::RecordNotFound)
      end

      expect(projekt_page.reload.slug).not_to eq "umbenannt"
      expect(projekt_page.title).not_to eq "Umbenannt"
    end

    it "cannot be deleted through the landing pages" do
      login_as(create(:administrator).user)

      expect { delete adm_landing_pages_landing_page_path(footer_page) }
        .to raise_error(ActiveRecord::RecordNotFound)
      expect(SiteCustomization::Page.exists?(footer_page.id)).to be true
    end
  end

  describe "deleting a landing page" do
    it "deletes it for administrators and managers of all pages" do
      [create(:administrator).user, landing_page_manager(manage_all: true)].each do |user|
        deleted = create_landing_page("weg-#{user.id}")
        login_as(user)

        delete adm_landing_pages_landing_page_path(deleted)

        expect(SiteCustomization::Page.exists?(deleted.id)).to be false
        expect(response).to redirect_to(adm_landing_pages_root_path)
      end
    end

    it "is refused to its own manager" do
      login_as(landing_page_manager(page))

      delete adm_landing_pages_landing_page_path(page)

      expect(SiteCustomization::Page.exists?(page.id)).to be true
      expect(response).to redirect_to(adm_landing_pages_root_path)
    end
  end

  describe "ordering the landing pages" do
    before do
      page.update_columns(landing_nav_position: 1)
      other_page.update_columns(landing_nav_position: 2)
    end

    def reorder(*pages)
      patch reorder_adm_landing_pages_landing_pages_path,
            params: { tree: pages.map { |ordered| { id: ordered.id } } }, as: :json
    end

    it "is refused to a manager of a single page" do
      login_as(landing_page_manager(page))

      reorder(other_page, page)

      expect(response).to redirect_to(adm_landing_pages_root_path)
      expect(page.reload.landing_nav_position).to eq 1
      expect(other_page.reload.landing_nav_position).to eq 2
    end

    it "is open to administrators and managers of all landing pages" do
      [create(:administrator).user, landing_page_manager(manage_all: true)].each do |user|
        login_as(user)

        reorder(other_page, page)

        expect(response).to have_http_status(:ok)
        expect(other_page.reload.landing_nav_position).to eq 1
        expect(page.reload.landing_nav_position).to eq 2

        reorder(page, other_page)
      end
    end

    it "does not take pages that are not landing pages" do
      footer_page = SiteCustomization::Page.footer_pages.find_by!(footer_key: "impressum")
      login_as(create(:administrator).user)

      expect { reorder(footer_page, page) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end
