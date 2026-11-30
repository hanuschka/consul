require "rails_helper"

describe "Verifying an account by SMS", type: :request do
  let(:user) { create(:user, residence_verified_at: Time.current, document_number: "12345678Z") }

  def request_code(phone = "0171 1234567")
    post sms_path, params: { sms: { phone: phone } }
  end

  def enter_code(code)
    put sms_path, params: { sms: { confirmation_code: code } }
  end

  def sent_code
    user.reload.sms_confirmation_code
  end

  before do
    Sms::Adapters::Log.deliveries.clear
    login_as(user)
  end

  describe "access" do
    context "without a confirmed residence" do
      let(:user) { create(:user) }

      it "sends the user to the residence check first" do
        get new_sms_path

        expect(response).to redirect_to(new_residence_path)
      end
    end

    context "with a fully verified account" do
      let(:user) { create(:user, :verified, residence_verified_at: Time.current) }

      it "sends the user to the account page" do
        get new_sms_path

        expect(response).to redirect_to(account_path)
      end
    end
  end

  describe "requesting a code" do
    it "sends a four-character code and opens the code form" do
      request_code

      expect(response).to redirect_to(edit_sms_path)
      expect(sent_code.length).to eq 4
      expect(Sms::Adapters::Log.deliveries.size).to eq 1
    end

    it "locks further requests after five codes, at first for 32 minutes" do
      set_setting("extended_option.gdpr.devise_timeout_min", "60")

      freeze_time do
        5.times { request_code }

        get new_sms_path
        expect(response).to redirect_to(account_path)
        expect(flash[:alert]).to eq I18n.t("verification.alert.lock")

        travel 33.minutes
        get new_sms_path
        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "entering the code" do
    before { request_code }

    it "confirms the number, reaches the second level and asks for the letter next" do
      enter_code(sent_code)

      user.reload
      expect(user.confirmed_phone).to eq "+491711234567"
      expect(user).to be_level_two_verified
      expect(user).not_to be_level_three_verified
      expect(response).to redirect_to(new_letter_path)
    end

    it "fully verifies the account when the number is on the list of verified persons" do
      VerifiedUser.create!(document_number: "12345678Z", phone: "+491711234567")

      enter_code(sent_code)

      expect(user.reload).to be_level_three_verified
      expect(response).to redirect_to(account_path)
    end

    it "does not confirm the number with a wrong code" do
      enter_code("falsch")

      expect(response).to have_http_status(:ok)
      expect(user.reload.confirmed_phone).to be_nil
    end

    it "does not count wrong codes and still accepts the right one afterwards" do
      6.times { enter_code("falsch") }
      expect(Lock.find_by(user: user).tries).to eq 1

      enter_code(sent_code)

      expect(user.reload.confirmed_phone).to eq "+491711234567"
    end
  end
end
