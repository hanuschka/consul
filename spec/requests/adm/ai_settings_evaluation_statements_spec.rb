require "rails_helper"

describe "Switch for statements in /adm/ai_settings" do
  let(:admin) { create(:administrator).user }
  let(:setting) { Setting.find_or_create_by!(key: EvaluationStatements::SETTING_KEY) }

  before do
    admin.update_column(:locale, "de")
    allow(Ai::Settings).to receive(:feature_enabled?).and_return(true)
    allow_any_instance_of(ActionView::Base).to receive_messages(
      stylesheet_link_tag: "", javascript_include_tag: ""
    )
    setting
    sign_in admin
  end

  it "is off by default" do
    expect(Setting.defaults.stringify_keys.fetch(EvaluationStatements::SETTING_KEY)).to be_nil
    expect(EvaluationStatements).not_to be_enabled
  end

  it "offers on and off with an explanation" do
    get adm_ai_settings_path

    page = Capybara.string(response.body)
    expect(page).to have_content("Aussagen und Themen in Beiträgen finden")
    expect(page).to have_select("Aussagen und Themen in Beiträgen finden",
                                     options: %w[Aus Ein], selected: "Aus")
    expect(page).to have_content("auf der Projektseite erscheinen sie nur, wenn Sie sie dort einblenden")
    expect(page).to have_no_content("nur im Adminbereich")
  end

  it "names the model that reads the contributions" do
    get adm_ai_settings_path

    row = Capybara.string(response.body).find("tr", text: "Aussagen und Themen in Beiträgen finden")
    expect(row).to have_content(Ai::Settings::LIGHT_MODEL)
  end

  it "switches on and off again" do
    patch adm_ai_setting_path(setting), params: { setting: { value: "active" }}
    expect(EvaluationStatements).to be_enabled

    patch adm_ai_setting_path(setting), params: { setting: { value: "" }}
    expect(EvaluationStatements).not_to be_enabled
  end

  it "stays off while the instance has no AI" do
    setting.update!(value: "active")
    allow(Ai::Settings).to receive(:feature_enabled?).and_return(false)

    expect(EvaluationStatements).not_to be_enabled
  end

  it "does not appear in the old backend" do
    get admin_ai_settings_path

    expect(response.body).not_to include(EvaluationStatements::SETTING_KEY)
    expect(response.body).not_to include("Aussagen und Themen in Beiträgen finden")
  end
end
