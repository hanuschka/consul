require "rails_helper"

describe "Resetting a password", type: :request do
  let(:password) { "Aa12345678!" }
  let(:new_password) { "Neu-Passwort9" }
  let(:user) { create(:user, password: password) }

  def reset_with(token, password)
    put user_password_path, params: {
      user: { reset_password_token: token, password: password, password_confirmation: password }
    }
  end

  describe "reset link" do
    it "sets the new password within six hours" do
      token = user.send_reset_password_instructions

      travel(5.hours) { reset_with(token, new_password) }

      expect(user.reload.valid_password?(new_password)).to be true
    end

    it "no longer works after six hours" do
      token = user.send_reset_password_instructions

      travel(7.hours) { reset_with(token, new_password) }

      expect(user.reload.valid_password?(password)).to be true
    end
  end

  describe "password rules" do
    let(:token) { user.send_reset_password_instructions }

    it "rejects a password shorter than 8 characters" do
      reset_with(token, "Aa1234!")

      expect(user.reload.valid_password?(password)).to be true
    end

    it "accepts a password of 8 characters" do
      reset_with(token, "Aa12345!")

      expect(user.reload.valid_password?("Aa12345!")).to be true
    end

    it "rejects a password longer than 72 characters" do
      reset_with(token, "Aa1!#{"x" * 70}")

      expect(user.reload.valid_password?(password)).to be true
    end

    it "rejects the current password as the new password" do
      user.update(password: password, password_confirmation: password)

      expect(user.errors.of_kind?(:password, :equal_to_current_password)).to be true
    end
  end

  describe "for an account that is not confirmed yet" do
    let!(:unconfirmed) { create(:user, :unconfirmed) }

    it "sends the confirmation email instead of a reset link" do
      expect { post user_password_path, params: { user: { email: unconfirmed.email } } }
        .to have_enqueued_mail(DeviseMailer, :confirmation_instructions)

      expect(unconfirmed.reload.reset_password_token).to be_nil
    end
  end
end
