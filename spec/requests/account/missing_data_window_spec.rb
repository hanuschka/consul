require "rails_helper"

# What an account lacks to take part in a phase, asked for in the window on the page of the
# note (CON-3642). Saving stays with account#update_missing_data.
describe "Missing account data in the window on the same page", type: :request do
  let(:user) { create(:user) }
  let(:phase) { create(:proposal_phase, active: true, geozone_restricted: "only_citizens") }

  def open_window(params = {})
    get missing_data_account_path({ projekt_phase_id: phase.id, format: :js }.merge(params)), xhr: true
  end

  it "answers the form with the postcode the phase asks for" do
    sign_in(user)
    open_window

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq "text/javascript"
    expect(response.body).to include("App.AuthWindow.show(")
    expect(response.body).to include("auth-window-title")
    expect(response.body).to include(I18n.t("custom.polls.detail.gate.title.data"))
    expect(response.body).to include("auth-window-plz")
    expect(response.body).to include(update_missing_data_account_path)
    expect(response.body).not_to include("auth-window-birth")
  end

  it "asks for the date of birth where the phase has an age range" do
    phase.update!(geozone_restricted: "no_restriction", age_restriction: create(:age_range))
    sign_in(user)
    open_window

    expect(response.body).to include("auth-window-birth")
    expect(response.body).not_to include("auth-window-plz")
  end

  it "does not ask for what the account already has" do
    user.update_columns(plz: 80331)
    sign_in(user)
    open_window

    expect(response.body).to eq "window.location.href = \"#{verification_path}\";"
  end

  it "leads a verified account to the verification, which checks its postcode" do
    user.update_columns(verified_at: Time.current)
    sign_in(user)
    open_window

    expect(response.body).to eq "window.location.href = \"#{verification_path}\";"
  end

  it "leads to the verification when the phase is not known" do
    sign_in(user)
    open_window(projekt_phase_id: 0)

    expect(response.body).to eq "window.location.href = \"#{verification_path}\";"
  end

  it "keeps the way back inside the platform" do
    sign_in(user)
    open_window(return_to: "//evil.example/steal")

    expect(response.body).to include("App.AuthWindow.show(")
    expect(response.body).not_to include("evil.example")
  end

  it "carries the page of the note as the way back for a form sent without scripts" do
    sign_in(user)
    open_window(return_to: "/proposals/7")

    expect(response.body).to include("/proposals/7")
  end

  it "leads to the verification as a page" do
    sign_in(user)

    get missing_data_account_path(projekt_phase_id: phase.id)

    expect(response).to redirect_to(verification_path)
  end

  it "asks a visitor without a session to sign in" do
    open_window

    expect(response).to have_http_status(:unauthorized)

    get missing_data_account_path(projekt_phase_id: phase.id)

    expect(response).to redirect_to(new_user_session_path)
  end
end
