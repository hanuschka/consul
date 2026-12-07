require "rails_helper"

describe "Adm projekt settings", type: :request do
  let(:projekt) { create(:projekt) }
  let(:setting) { projekt.projekt_settings.find_by!(key: "projekt_option.general.external_participation_link") }
  let(:actor) { create(:administrator).user }

  before { login_as(actor) }

  def update_setting(value)
    patch adm_projekts_projekt_setting_path(setting), params: { projekt_setting: { value: value } }, as: :json
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  it "saves the value and answers with the id and the value" do
    update_setting("https://example.org/participate")

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("id" => setting.id, "value" => "https://example.org/participate")
    expect(setting.reload.value).to eq "https://example.org/participate"
  end

  it "records an audit entry for the change" do
    expect { update_setting("https://example.org/participate") }.to change { setting.audits.count }.by(1)
  end

  it "touches the projekt" do
    expect { update_setting("https://example.org/participate") }.to change { projekt.reload.updated_at }
  end

  context "as a projekt manager with manage on the projekt" do
    let(:actor) { manager_user(:manage) }

    it "may change a setting" do
      update_setting("https://example.org/participate")

      expect(setting.reload.value).to eq "https://example.org/participate"
    end
  end

  context "as a projekt manager with another permission only" do
    let(:actor) { manager_user(:moderate) }

    it "is redirected" do
      update_setting("https://example.org/participate")

      expect(response).to redirect_to root_path
      expect(setting.reload.value).not_to eq "https://example.org/participate"
    end
  end

  context "as a plain user" do
    let(:actor) { create(:user) }

    it "is redirected" do
      update_setting("https://example.org/participate")

      expect(response).to redirect_to root_path
      expect(setting.reload.value).not_to eq "https://example.org/participate"
    end
  end
end
