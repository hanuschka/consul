require "rails_helper"

describe "Header title of a landing page", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def create_landing_page(**attributes)
    SiteCustomization::Page.create!(title: "Navi", header_title: "Jena NAVI",
                                    subtitle: "Angebote in deiner Nähe",
                                    slug: "navi", status: "published", landing: true, **attributes)
  end

  def heading
    get page_path("navi")

    Capybara.string(response.body).find("h1.homepage-image-header--title")
  end

  it "keeps the header title small above the large subtitle by default" do
    create_landing_page

    title = heading

    expect(title[:class].split).not_to include "-title-large"
    expect(title.find("b").text.strip).to eq "Angebote in deiner Nähe"
    expect(title.text.squish).to eq "Jena NAVI Angebote in deiner Nähe"
  end

  it "puts the header title large on top and the subtitle small below when the page asks for it" do
    create_landing_page(landing_header_title_large: true)

    title = heading

    expect(title[:class].split).to include "-title-large"
    expect(title.find("b").text.strip).to eq "Jena NAVI"
    expect(title.text.squish).to eq "Jena NAVI Angebote in deiner Nähe"
    expect(Capybara.string(response.body)).to have_css("h1", count: 1)
  end

  it "leaves the homepage as it is" do
    create_landing_page(landing_header_title_large: true)
    set_setting("extended_option.general.title", "Mitmachen")
    set_setting("extended_option.general.subtitle", "Beteiligung in Jena")

    get root_path

    title = Capybara.string(response.body).find("h1.homepage-image-header--title")
    expect(title[:class].split).not_to include "-title-large"
    expect(title.find("b").text.strip).to eq "Beteiligung in Jena"
  end
end

describe "Header title of a landing page in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:landing_page) do
    SiteCustomization::Page.create!(title: "Navi", slug: "navi", status: "draft", landing: true)
  end

  before { login_as(admin) }

  it "offers the large header title on the landing page and stores it" do
    get edit_adm_landing_pages_landing_page_path(landing_page)

    label_key = "adm.attribute_editor.site_customization/page.landing.landing_header_title_large_label"
    expect(response.body).to include(I18n.t(label_key))

    patch adm_landing_pages_landing_page_path(landing_page),
          params: { attribute: "landing_header_title_large", kind: "boolean",
                    site_customization_page: { landing_header_title_large: "1" }},
          headers: { "Accept" => "text/vnd.turbo-stream.html" }

    expect(landing_page.reload.landing_header_title_large).to be true
  end
end
