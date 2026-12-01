require "rails_helper"

describe "The same person registering twice", type: :request do
  let(:person) do
    { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1), plz: "53721",
      gender: "female", city_name: "Siegburg", street_name: "Hauptstraße", street_number: "5" }
  end

  let(:registration_params) do
    {
      user: {
        username: "Zweitkonto",
        email: "zweite-adresse@example.org",
        password: "Aa12345678!",
        password_confirmation: "Aa12345678!",
        terms_data_storage: "1",
        terms_data_protection: "1",
        terms_general: "1",
        gender: "female",
        first_name: "ERIKA",
        last_name: "muster",
        date_of_birth: "1980-05-01",
        city_name: "Siegburg",
        plz: "53721",
        street_name: "Hauptstraße",
        street_number: "5"
      }
    }
  end

  before do
    set_setting("extra_fields.registration.extended", "active")
    set_setting("extra_fields.registration.check_documents", nil)
    set_setting("feature.melderegister", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def register
    post user_registration_path, params: registration_params
  end

  context "when a verified account with the same person data exists" do
    before do
      existing = create(:user, :verified, email: "erste-adresse@example.org", **person)
      existing.update_column(:unique_stamp, existing.prepare_unique_stamp)
    end

    it "does not create the second account, whatever the capitalisation of the name" do
      expect { register }.not_to change(User, :count)
    end
  end

  context "when only an unverified account with the same person data exists" do
    before { create(:user, email: "erste-adresse@example.org", **person) }

    it "creates the second account" do
      expect { register }.to change(User, :count).by(1)
    end
  end
end
