require "rails_helper"

describe "Availability of sign-in with SMS code", type: :request do
  let(:projekt_phase) { create(:proposal_phase, user_status: "registered") }
  let(:sms_setting) { projekt_phase.settings.find_by!(key: "feature.general.sms_login") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    sms_setting.update!(value: "active")
    Sms::Adapters::Log.deliveries.clear
  end

  def sent_code
    Sms::Adapters::Log.deliveries.last[:text][/\b\d{6}\b/]
  end

  it "shows the number form for a phase with SMS sign-in on" do
    get new_sms_sign_in_path(projekt_phase_id: projekt_phase.id)

    expect(response).to have_http_status(:ok)
  end

  it "is not available without a phase" do
    expect { get new_sms_sign_in_path }.to raise_error(ActionController::RoutingError)
  end

  it "is not available for an unknown phase" do
    expect do
      get new_sms_sign_in_path(projekt_phase_id: 0)
    end.to raise_error(ActionController::RoutingError)
  end

  it "is not available for a phase with SMS sign-in off" do
    sms_setting.update!(value: "")

    expect do
      get new_sms_sign_in_path(projekt_phase_id: projekt_phase.id)
    end.to raise_error(ActionController::RoutingError)
  end

  it "is not available for a phase that requires verified users" do
    projekt_phase.update!(user_status: "verified")

    expect do
      get new_sms_sign_in_path(projekt_phase_id: projekt_phase.id)
    end.to raise_error(ActionController::RoutingError)
  end

  it "does not send a code once the phase turned SMS sign-in off" do
    get new_sms_sign_in_path(projekt_phase_id: projekt_phase.id)
    sms_setting.update!(value: "")

    expect do
      post sms_sign_in_path, params: { phone: "0171 1234567" }
    end.to raise_error(ActionController::RoutingError)
    expect(Sms::Adapters::Log.deliveries).to be_empty
  end

  it "does not sign in once the phase turned SMS sign-in off" do
    get new_sms_sign_in_path(projekt_phase_id: projekt_phase.id)
    post sms_sign_in_path, params: { phone: "0171 1234567" }
    code = sent_code
    sms_setting.update!(value: "")

    expect do
      post sms_sign_in_code_path, params: { code: code }
    end.to raise_error(ActionController::RoutingError)
    expect(User.find_by(confirmed_phone: "+491711234567")).to be_nil
  end

  it "forgets the phase after signing in" do
    get new_sms_sign_in_path(projekt_phase_id: projekt_phase.id)
    post sms_sign_in_path, params: { phone: "0171 1234567" }
    post sms_sign_in_code_path, params: { code: sent_code }

    expect(session[:sms_sign_in_projekt_phase_id]).to be_nil
  end
end
