require "rails_helper"

describe "Extended registration", type: :request do
  let(:email) { "erweitert@example.org" }

  let(:base_params) do
    {
      username: "Erweiterte Nutzerin",
      email: email,
      password: "Aa12345678!",
      password_confirmation: "Aa12345678!",
      terms_data_storage: "1",
      terms_data_protection: "1",
      terms_general: "1",
      gender: "female",
      first_name: "Erika",
      last_name: "Muster",
      date_of_birth: "1980-05-01"
    }
  end

  let(:manual_address) do
    { city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5" }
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

  def register(user_params, address_selection = {})
    post user_registration_path, params: { user: user_params }.merge(address_selection)
  end

  def created_user
    User.find_by(email: email)
  end

  describe "personal data" do
    %i[gender first_name last_name date_of_birth].each do |field|
      it "does not create an account without #{field}" do
        expect { register(base_params.merge(manual_address).merge(field => "")) }
          .not_to change(User, :count)
      end
    end
  end

  context "without uploaded addresses" do
    %i[city_name plz street_name street_number].each do |field|
      it "does not create an account without #{field}" do
        expect { register(base_params.merge(manual_address).merge(field => "")) }
          .not_to change(User, :count)
      end
    end
  end

  context "with uploaded addresses" do
    let!(:address) { create(:registered_address, street_name: "Hauptstraße", plz: "53721", city_name: "Siegburg") }

    def picked_from_list
      {
        form_registered_address_city_id: address.registered_address_city_id.to_s,
        form_registered_address_street_id: address.registered_address_street_id.to_s,
        form_registered_address_id: address.id.to_s
      }
    end

    def not_in_list
      { form_registered_address_city_id: "0", form_registered_address_street_id: "0",
        form_registered_address_id: "0" }
    end

    it "creates the account with an address picked from the list and copies its postal code" do
      expect { register(base_params, picked_from_list) }.to change(User, :count).by(1)
      expect(created_user.registered_address).to eq(address)
      expect(created_user.plz).to eq(53721)
    end

    it "creates the account with 'not in the list' and a complete address typed by hand" do
      expect { register(base_params.merge(manual_address), not_in_list) }.to change(User, :count).by(1)
      expect(created_user.registered_address).to be_nil
    end

    it "does not create an account with 'not in the list' and no address typed" do
      expect { register(base_params, not_in_list) }.not_to change(User, :count)
    end

    it "does not create an account when nothing was picked from the list" do
      empty_selection = { form_registered_address_city_id: "", form_registered_address_street_id: "",
                          form_registered_address_id: "" }

      expect { register(base_params, empty_selection) }.not_to change(User, :count)
    end
  end

  describe "document check" do
    before { set_setting("extra_fields.registration.check_documents", "active") }

    it "does not create an account without document type and last digits" do
      expect { register(base_params.merge(manual_address)) }.not_to change(User, :count)
    end

    it "creates the account with document type and last digits" do
      params = base_params.merge(manual_address).merge(document_type: "1", document_last_digits: "1234")

      expect { register(params) }.to change(User, :count).by(1)
    end
  end
end
