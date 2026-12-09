require "rails_helper"

describe User, "registration rules" do
  describe "password rules" do
    def user_with_password(password, confirmation: password)
      build(:user, password: password, password_confirmation: confirmation)
    end

    it "accepts 8 characters with upper case, lower case and a digit" do
      expect(user_with_password("Abcdefg1")).to be_valid
    end

    it "accepts lower case, a digit and a special character without upper case" do
      expect(user_with_password("abcdef1!")).to be_valid
    end

    it "rejects a password with only two kinds of characters" do
      expect(user_with_password("abcdefg1")).not_to be_valid
    end

    it "rejects a password shorter than 8 characters" do
      expect(user_with_password("Abcde1!")).not_to be_valid
    end

    it "rejects a password longer than 72 characters" do
      expect(user_with_password("Aa1!" + "a" * 69)).not_to be_valid
    end

    it "rejects a confirmation that does not match" do
      expect(user_with_password("Abcdefg1", confirmation: "Abcdefg2")).not_to be_valid
    end

    it "rejects changing the password to the current one" do
      user = create(:user, password: "Abcdefg1", password_confirmation: "Abcdefg1")

      user.password = user.password_confirmation = "Abcdefg1"

      expect(user).not_to be_valid
    end
  end

  describe "password expiry" do
    it "makes an administrator change a password older than one year" do
      admin = create(:administrator).user
      admin.update_column(:password_changed_at, 13.months.ago)

      expect(admin.need_change_password?).to be true
    end

    it "never makes a regular user change their password" do
      user = create(:user)
      user.update_column(:password_changed_at, 3.years.ago)

      expect(user.need_change_password?).to be false
    end
  end

  describe "password reset link" do
    it "is valid for 6 hours" do
      user = create(:user)

      user.reset_password_sent_at = 5.hours.ago
      expect(user.reset_password_period_valid?).to be true

      user.reset_password_sent_at = 7.hours.ago
      expect(user.reset_password_period_valid?).to be false
    end
  end

  describe "session timeout" do
    it "signs users out after 30 minutes of inactivity by default" do
      set_setting("extended_option.gdpr.devise_timeout_min", "30")

      expect(User.timeout_in).to eq(30.minutes)
    end

    it "follows the GDPR setting without a restart" do
      set_setting("extended_option.gdpr.devise_timeout_min", "45")

      expect(User.timeout_in).to eq(45.minutes)
    end
  end

  describe "extended registration exceptions" do
    before { set_setting("extra_fields.registration.extended", "active") }

    it "does not ask guests for any extra data" do
      expect(User.new(guest: true).extended_registration?).to be false
    end

    it "does not ask for extra data when the city creates an account on behalf of a citizen" do
      expect(User.new(created_on_behalf_of: true).extended_registration?).to be false
    end
  end

  describe "guest accounts" do
    it "need neither extra fields nor the data storage consent" do
      guest = User.new(username: "guest_1", email: "guest_1@example.com", guest: true,
                       terms_data_protection: true, terms_general: true,
                       confirmed_at: Time.current, skip_password_validation: true)

      expect(guest).to be_valid
    end
  end

  describe "verifying a second account of the same person" do
    let(:person) do
      { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1), plz: "53721" }
    end

    it "fails while the first account is verified" do
      set_setting("feature.melderegister", nil)
      first = create(:user, email: "erste-adresse@example.org", **person)
      second = create(:user, email: "zweite-adresse@example.org", **person)
      first.verify!

      expect(second.verify!).to be false
      expect(second.reload.verified_at).to be_nil
    end
  end
end
