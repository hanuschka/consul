require "rails_helper"

describe "Footer pages in /adm", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    SiteCustomization::Page.footer_pages.where(footer_key: %w[netiquette open_source]).destroy_all
    login_as(create(:administrator).user)
  end

  def open_list
    get adm_site_customization_pages_path

    expect(response).to have_http_status(:ok)
    expect(SiteCustomization::Page.footer_pages.pluck(:footer_key))
      .to match_array(SiteCustomization::Page::FOOTER_KEYS)
  end

  def seed_page(key)
    load Rails.root.join("db", "pages", "#{key}.rb")
  end

  def netiquette
    SiteCustomization::Page.find_by!(footer_key: "netiquette")
  end

  context "when a page without a projekt has the URL in another case" do
    let!(:existing) do
      SiteCustomization::Page.create!(slug: "Netiquette", title: "Our rules", status: "published")
    end

    it "reuses the page under the lower-case URL" do
      open_list

      expect(netiquette).to eq(existing)
      expect(netiquette).to have_attributes(slug: "netiquette", title: "Our rules", status: "published")
    end

    it "reuses it in the release task as well" do
      seed_page("netiquette")

      expect(netiquette).to eq(existing)
      expect(netiquette.slug).to eq("netiquette")
    end
  end

  context "when a projekt page has the URL" do
    let(:projekt_page) { create(:projekt).page }

    before { projekt_page.update_columns(slug: "netiquette") }

    it "leaves the projekt page alone and creates a draft under a free URL" do
      open_list

      expect(projekt_page.reload).to have_attributes(slug: "netiquette", footer_key: nil)
      expect(netiquette).to have_attributes(slug: "netiquette-2", status: "draft")
    end

    it "does the same in the release task" do
      seed_page("netiquette")

      expect(projekt_page.reload).to have_attributes(slug: "netiquette", footer_key: nil)
      expect(netiquette).to have_attributes(slug: "netiquette-2", status: "draft")
    end
  end

  it "creates missing pages as drafts under their own URL" do
    open_list

    expect(netiquette).to have_attributes(slug: "netiquette", status: "draft")
  end
end
