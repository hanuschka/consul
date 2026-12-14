require "rails_helper"

describe "Navigation over the header image in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:landing_page) do
    SiteCustomization::Page.create!(title: "Mobilität", slug: "mobil", status: "draft", landing: true)
  end
  let(:options) do
    %w[veil clear_dark clear_light].map do |option|
      I18n.t("setting.extended_option.general.homepage_navigation_over_header_options.#{option}")
    end
  end

  before { login_as(admin) }

  it "offers the three values on the homepage settings" do
    get adm_homepage_path

    label = I18n.t("setting.extended_option.general.homepage_navigation_over_header")
    expect(response.body).to include(label)
    options.each { |option| expect(response.body).to include(option) }
  end

  it "changes the homepage setting" do
    setting = Setting.find_by!(key: "extended_option.general.homepage_navigation_over_header")

    patch adm_attribute_path(record_type: "setting", id: setting.id),
          params: {
            attribute: "value",
            kind: "select",
            field_token: Adm::AttributeEditorToken.generate(setting, "value", "select"),
            setting: { value: "clear_light" }
          }

    expect(Setting["extended_option.general.homepage_navigation_over_header"]).to eq "clear_light"
  end

  it "offers the three values on a landing page" do
    get edit_adm_landing_pages_landing_page_path(landing_page)

    label_key = "adm.attribute_editor.site_customization/page.landing.landing_navigation_over_header_label"
    expect(response.body).to include(I18n.t(label_key))
    options.each { |option| expect(response.body).to include(option) }
  end

  it "stores a known value of a landing page and leaves an unknown one out" do
    patch adm_landing_pages_landing_page_path(landing_page),
          params: { attribute: "landing_navigation_over_header", kind: "select",
                    site_customization_page: { landing_navigation_over_header: "clear_dark" }},
          headers: turbo_stream

    expect(landing_page.reload.landing_navigation_over_header).to eq "clear_dark"

    patch adm_landing_pages_landing_page_path(landing_page),
          params: { attribute: "landing_navigation_over_header", kind: "select",
                    site_customization_page: { landing_navigation_over_header: "purple" }},
          headers: turbo_stream

    expect(landing_page.reload.landing_navigation_over_header).to eq "clear_dark"
  end
end
