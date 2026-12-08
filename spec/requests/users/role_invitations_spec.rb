require "rails_helper"

describe "Registering through a role invitation", type: :request do
  let(:invited_email) { "neue.projektleitung@stadt.example" }

  let(:registration_params) do
    {
      user: {
        username: "Neue Projektleitung",
        email: invited_email,
        password: "Aa12345678!",
        password_confirmation: "Aa12345678!",
        terms_data_storage: "1",
        terms_data_protection: "1",
        terms_general: "1"
      }
    }
  end

  before do
    set_setting("extra_fields.registration.extended", nil)
    set_setting("extra_fields.registration.check_documents", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def invite(role_type)
    PendingRoleAssignment.create!(email: invited_email, role_type: role_type)
  end

  def register(token: nil, email: invited_email)
    params = registration_params.deep_merge(user: { email: email })
    params[:invitation_token] = token if token
    post user_registration_path, params: params
  end

  def registered_user
    User.find_by(email: invited_email)
  end

  context "with the link from the invitation email" do
    it "confirms the account at once and grants the role" do
      invitation = invite("ProjektManager")

      register(token: invitation.invitation_token)

      expect(registered_user).to be_confirmed
      expect(ProjektManager.exists?(user_id: registered_user.id)).to be true
    end

    it "deletes the invitation once it is used" do
      invitation = invite("ProjektManager")

      expect { register(token: invitation.invitation_token) }.to change(PendingRoleAssignment, :count).by(-1)
    end

    it "sends project managers to the project area" do
      register(token: invite("ProjektManager").invitation_token)

      expect(response).to redirect_to(adm_projekts_root_path)
    end

    it "ignores the link when a different email address is entered" do
      invitation = invite("ProjektManager")

      register(token: invitation.invitation_token, email: "jemand.anders@example.org")

      other = User.find_by(email: "jemand.anders@example.org")
      expect(other).not_to be_confirmed
      expect(ProjektManager.exists?(user_id: other.id)).to be false
    end
  end

  context "registering normally with an invited email address" do
    it "still grants the role, but the email has to be confirmed as usual" do
      invite("ProjektManager")

      register

      expect(ProjektManager.exists?(user_id: registered_user.id)).to be true
      expect(registered_user).not_to be_confirmed
      expect(response).to redirect_to(users_sign_up_success_path)
    end
  end

  context "with an invitation that was withdrawn" do
    it "does not grant the role" do
      invitation = invite("ProjektManager")
      invitation.destroy!

      register(token: invitation.invitation_token)

      expect(ProjektManager.exists?(user_id: registered_user.id)).to be false
    end
  end
end
