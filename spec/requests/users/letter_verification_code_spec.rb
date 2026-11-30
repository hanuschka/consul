require "rails_helper"

describe "Entering the verification code from the letter", type: :request do
  let(:person) do
    { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1), plz: "96103" }
  end
  let(:user) { create(:user, **person, bam_letter_verification_code: 12_345_678) }

  before do
    set_setting("feature.melderegister", nil)
    login_as(user)
  end

  def enter_code(code)
    patch check_user_verification_code_path, params: { user: { bam_letter_verification_code: code } }
  end

  it "has a short address to type from the letter" do
    get "/code"

    expect(response).to redirect_to("/users/sign_up/user_verification_code")
  end

  it "verifies the user who enters the right code" do
    enter_code("12345678")

    expect(user.reload.verified_at).to be_present
    expect(response).to redirect_to(root_path)
    expect(flash[:notice]).to eq I18n.t("custom.sign_up.check_user_verification_code.user_verified", locale: :de)
  end

  it "shows the form again for a wrong code" do
    enter_code("87654321")

    expect(user.reload.verified_at).to be_nil
    expect(response).to have_http_status(:ok)
  end

  it "accepts the code before an admin has marked the letter as sent" do
    expect(user.bam_letter_verification_code_sent_at).to be_nil

    enter_code("12345678")

    expect(user.reload.verified_at).to be_present
  end

  it "does not limit the number of attempts" do
    10.times { |attempt| enter_code((11_111_111 + attempt).to_s) }

    enter_code("12345678")

    expect(user.reload.verified_at).to be_present
  end

  it "verifies even when another verified account is the same person" do
    other = create(:user, :verified, **person, email: "erika@example.org")
    other.update_column(:unique_stamp, other.prepare_unique_stamp)

    enter_code("12345678")

    expect(user.reload.verified_at).to be_present
    expect(user.unique_stamp).to be_nil
  end
end
