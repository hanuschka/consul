require "rails_helper"

describe "Look of the project head in /adm", type: :request do
  let(:key) { "extended_option.general.projekt_head_style" }
  let(:setting) { Setting.find_by!(key: key) }

  before { login_as(create(:administrator).user) }

  def shown_choice
    get adm_homepage_path

    label = I18n.t("setting.#{key}")
    expect(response.body).to include(label)

    Nokogiri::HTML(response.body).css("select").find do |select|
      select.css("option").map { |option| option["value"] } == Setting::PROJEKT_HEAD_STYLES
    end
  end

  it "offers both looks right below the brand colour" do
    options = shown_choice.css("option").map(&:text)

    names = Setting::PROJEKT_HEAD_STYLES.map { |style| I18n.t("setting.#{key}_options.#{style}") }

    expect(options).to eq names

    labels = %W[brand_color #{key} extended_option.general.city_name].map { |name| I18n.t("setting.#{name}") }
    positions = labels.map { |label| response.body.index(">#{label}") || response.body.index(label) }
    expect(positions).to eq positions.sort
  end

  it "saves the choice and shows it again" do
    patch adm_attribute_path(record_type: "setting", id: setting.id),
          params: {
            attribute: "value",
            kind: "select",
            field_token: Adm::AttributeEditorToken.generate(setting, "value", "select"),
            setting: { value: "plain" }
          }

    expect(Setting[key]).to eq "plain"
    expect(shown_choice.at_css("option[selected]")["value"]).to eq "plain"
  end
end
