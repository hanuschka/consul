require "rails_helper"

describe "Angebote settings in /adm", type: :request do
  let(:admin) { create(:administrator).user }
  let(:user) { create(:user) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.offers"] = false
    Setting["offers.reminder_interval"] = "off"
  end

  it "shows the module switch to an administrator" do
    login_as(admin)

    get adm_offers_settings_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(I18n.t("setting.process.offers"))
  end

  it "shows the reminder interval select to an administrator" do
    login_as(admin)

    get adm_offers_settings_path

    expect(response.body).to include(I18n.t("setting.offers.reminder_interval"))
    expect(response.body).to include(I18n.t("setting.offers.reminder_interval_options.quarterly"))
  end

  it "shows the switch for images and the module name to an administrator" do
    login_as(admin)

    get adm_offers_settings_path

    expect(response.body).to include(I18n.t("setting.offers.images"))
    expect(response.body).to include(I18n.t("setting.offers.feature_name"))
  end

  it "has images switched on and no module name by default" do
    expect(Setting.defaults[:"offers.images"]).to eq "active"
    expect(Setting.defaults[:"offers.feature_name"]).to be_nil
  end

  it "shows the switch for the collapsed map, which is off by default" do
    login_as(admin)

    get adm_offers_settings_path

    expect(response.body).to include(I18n.t("setting.offers.map_collapsed"))
    expect(Setting.defaults).to have_key(:"offers.map_collapsed")
    expect(Setting.defaults[:"offers.map_collapsed"]).to be_nil
  end

  it "shows the select for the start view, which is the cards by default" do
    login_as(admin)

    get adm_offers_settings_path

    expect(response.body).to include(I18n.t("setting.offers.default_view"))
    expect(response.body).to include(I18n.t("setting.offers.default_view_options.tiles"))
    expect(response.body).to include(I18n.t("setting.offers.default_view_options.rows"))
    expect(response.body).to include(I18n.t("setting.offers.default_view_options.table"))
    expect(Setting.defaults[:"offers.default_view"]).to eq "tiles"
  end

  it "turns any other user away" do
    login_as(user)

    get adm_offers_settings_path

    expect(response).to redirect_to(adm_root_path)
  end

  it "lets an administrator switch the module on" do
    login_as(admin)
    setting = Setting.find_by!(key: "process.offers")

    patch adm_attribute_path(record_type: "setting", id: setting.id),
          params: {
            attribute: "value",
            kind: "boolean",
            field_token: Adm::AttributeEditorToken.generate(setting, "value", "boolean"),
            setting: { value: "true" }
          }

    expect(Setting["process.offers"]).to be_present
  end

  describe "the dashboard and contact person tabs" do
    it "shows the dashboard settings to an administrator" do
      login_as(admin)

      get dashboard_adm_offers_settings_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(I18n.t("setting.adm.offers.intro_text"))
      expect(response.body).to include(I18n.t("setting.adm.offers.notice_active"))
    end

    it "shows the contact persons to an administrator" do
      login_as(admin)

      get contact_persons_adm_offers_settings_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(new_adm_offers_contact_person_path)
    end

    it "lets an administrator add a contact person for the offers" do
      login_as(admin)
      contact = create(:user)

      post adm_offers_contact_persons_path, params: { section_contact_person: { user_id: contact.id } }

      expect(response).to redirect_to(contact_persons_adm_offers_settings_path)
      expect(SectionContactPerson.for_section("offers").map(&:user)).to eq [contact]
    end

    it "turns any other user away from both tabs" do
      login_as(user)

      get dashboard_adm_offers_settings_path
      expect(response).to redirect_to(adm_root_path)

      get contact_persons_adm_offers_settings_path
      expect(response).to redirect_to(adm_root_path)
    end
  end

  describe "as an Angebote-Administrator" do
    before { login_as(create(:offer_manager).user) }

    def update_setting(key, kind, value)
      setting = Setting.find_by!(key: key)

      patch adm_attribute_path(record_type: "setting", id: setting.id),
            params: {
              attribute: "value",
              kind: kind,
              field_token: Adm::AttributeEditorToken.generate(setting, "value", kind),
              setting: { value: value }
            }
    end

    it "changes the reminder interval" do
      update_setting("offers.reminder_interval", "select", "quarterly")

      expect(Setting["offers.reminder_interval"]).to eq "quarterly"
    end

    it "changes the start view to the list" do
      update_setting("offers.default_view", "select", "list")

      expect(Setting["offers.default_view"]).to eq "list"
    end

    it "switches the images off" do
      Setting["offers.images"] = "active"

      update_setting("offers.images", "boolean", "")

      expect(Setting["offers.images"]).to be_blank
    end

    it "changes the module name" do
      update_setting("offers.feature_name", "string", "Angebotslandkarte")

      expect(Setting["offers.feature_name"]).to eq "Angebotslandkarte"
    end

    it "cannot switch the module on" do
      update_setting("process.offers", "boolean", "true")

      expect(Setting["process.offers"]).to be_blank
    end
  end
end
