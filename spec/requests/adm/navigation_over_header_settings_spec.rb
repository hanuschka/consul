require "rails_helper"

describe "Navigation over the header image in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:turbo_stream) { { "Accept" => "text/vnd.turbo-stream.html" } }
  let(:landing_page) do
    SiteCustomization::Page.create!(title: "Mobilität", slug: "mobil", status: "draft", landing: true)
  end
  let(:options) do
    %w[veil veil_dark clear].map do |option|
      I18n.t("setting.extended_option.general.homepage_navigation_over_header_options.#{option}")
    end
  end

  before { login_as(admin) }

  it "offers the veil on or off and the link colour on the homepage settings" do
    get adm_homepage_path

    label = I18n.t("setting.extended_option.general.homepage_navigation_over_header")
    expect(response.body).to include(label)
    options.each { |option| expect(response.body).to include(option) }
    expect(response.body).to include(I18n.t("setting.extended_option.general.homepage_navigation_link_color"))
  end

  it "changes the homepage settings" do
    style = Setting.find_by!(key: "extended_option.general.homepage_navigation_over_header")
    color = Setting.find_by!(key: "extended_option.general.homepage_navigation_link_color")

    patch adm_attribute_path(record_type: "setting", id: style.id),
          params: {
            attribute: "value",
            kind: "select",
            field_token: Adm::AttributeEditorToken.generate(style, "value", "select"),
            setting: { value: "clear" }
          }
    patch adm_attribute_path(record_type: "setting", id: color.id),
          params: {
            attribute: "value",
            kind: "color",
            field_token: Adm::AttributeEditorToken.generate(color, "value", "color"),
            setting: { value: "#ffffff" }
          }

    expect(Setting["extended_option.general.homepage_navigation_over_header"]).to eq "clear"
    expect(Setting["extended_option.general.homepage_navigation_link_color"]).to eq "#ffffff"
  end

  it "offers the veil on or off on a landing page" do
    get edit_adm_landing_pages_landing_page_path(landing_page)

    label_key = "adm.attribute_editor.site_customization/page.landing.landing_navigation_over_header_label"
    expect(response.body).to include(I18n.t(label_key))
    options.each { |option| expect(response.body).to include(option) }
  end

  it "stores a known value of a landing page and leaves an unknown one out" do
    patch adm_landing_pages_landing_page_path(landing_page),
          params: { attribute: "landing_navigation_over_header", kind: "select",
                    site_customization_page: { landing_navigation_over_header: "veil_dark" }},
          headers: turbo_stream

    expect(landing_page.reload.landing_navigation_over_header).to eq "veil_dark"

    patch adm_landing_pages_landing_page_path(landing_page),
          params: { attribute: "landing_navigation_over_header", kind: "select",
                    site_customization_page: { landing_navigation_over_header: "clear_light" }},
          headers: turbo_stream

    expect(landing_page.reload.landing_navigation_over_header).to eq "veil_dark"
  end
end
