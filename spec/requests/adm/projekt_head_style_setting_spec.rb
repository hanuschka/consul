require "rails_helper"

describe "Look of the project head in /adm", type: :request do
  let(:key) { "extended_option.general.projekt_head_style" }
  let(:setting) { Setting.find_by!(key: key) }

  before { login_as(create(:administrator).user) }

  def shown_choice
    get adm_features_path

    label = I18n.t("setting.#{key}")
    expect(response.body).to include(label)

    Nokogiri::HTML(response.body).css("select").find do |select|
      select.css("option").map { |option| option["value"] } == Setting::PROJEKT_HEAD_STYLES
    end
  end

  it "offers all four looks on the features page, in the section for the project pages" do
    options = shown_choice.css("option").map(&:text)

    names = Setting::PROJEKT_HEAD_STYLES.map { |style| I18n.t("setting.#{key}_options.#{style}") }

    expect(options).to eq names

    section = Nokogiri::HTML(response.body).css("section").find { |part| part.at_css("select") }
    expect(section.at_css("h2").text).to eq I18n.t("adm.features.show.projekt_pages_title")
  end

  it "is not part of the homepage settings" do
    get adm_homepage_path

    expect(response.body).not_to include(I18n.t("setting.#{key}"))
  end

  it "saves the choice and shows it again" do
    patch adm_attribute_path(record_type: "setting", id: setting.id),
          params: {
            attribute: "value",
            kind: "select",
            field_token: Adm::AttributeEditorToken.generate(setting, "value", "select"),
            setting: { value: "plain_soft" }
          }

    expect(Setting[key]).to eq "plain_soft"
    expect(shown_choice.at_css("option[selected]")["value"]).to eq "plain_soft"
  end
end
