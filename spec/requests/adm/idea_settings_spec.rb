require "rails_helper"

describe "Ideenmanagement settings in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:setting) { Setting.find_by!(key: "process.ideas") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.ideas"] = false
  end

  def switch_ideas(value)
    patch adm_attribute_path(record_type: "setting", id: setting.id),
          params: {
            attribute: "value",
            kind: "boolean",
            field_token: Adm::AttributeEditorToken.generate(setting, "value", "boolean"),
            setting: { value: value }
          }
  end

  it "shows the switch for the public idea platform to an administrator" do
    login_as(admin)

    get adm_ideas_settings_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("setting.process.ideas"))
  end

  it "lets an administrator switch the public idea platform on and off" do
    login_as(admin)

    switch_ideas("active")
    expect(Setting["process.ideas"]).to be_present

    switch_ideas("")
    expect(Setting["process.ideas"]).to be_blank
  end

  it "shows the switch to an idea manager, who cannot change it" do
    login_as(create(:idea_manager).user)

    get adm_ideas_settings_path
    expect(response.body).to include(I18n.t("setting.process.ideas"))

    switch_ideas("active")
    expect(Setting["process.ideas"]).to be_blank
  end

  describe "the public idea platform" do
    let!(:idea) { create(:idea, :accepted, title: "Mehr Bäume am Marktplatz") }

    it "is not reachable while the switch is off" do
      expect { get ideas_path }.to raise_error(FeatureFlags::FeatureDisabled)
    end

    it "lists the published ideas once the switch is on" do
      Setting["process.ideas"] = true

      get ideas_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Mehr Bäume am Marktplatz")
    end
  end
end
