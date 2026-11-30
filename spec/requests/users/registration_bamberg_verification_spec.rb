require "rails_helper"

describe "Registration with the Bamberg register check", type: :request do
  let(:registration_params) do
    {
      user: {
        username: "Erika Muster",
        email: "erika@example.org",
        password: "Aa12345678!",
        password_confirmation: "Aa12345678!",
        first_name: "Erika",
        last_name: "Muster",
        date_of_birth: "1980-05-01",
        document_type: "card",
        document_last_digits: "1234",
        terms_data_storage: "1",
        terms_data_protection: "1",
        terms_general: "1"
      }
    }
  end

  before do
    set_setting("feature.melderegister", nil)
    set_setting("extra_fields.registration.extended", nil)
    set_setting("extra_fields.registration.check_documents", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def register_with_listed(address)
    post user_registration_path, params: registration_params.merge(
      form_registered_address_city_id: address.registered_address_city_id.to_s,
      form_registered_address_street_id: address.registered_address_street_id.to_s,
      form_registered_address_id: address.id.to_s
    )
  end

  def registered_user
    User.find_by!(email: "erika@example.org")
  end

  it "asks the register about a citizen who picks a Bamberg address from the list" do
    address = create(:registered_address, city_name: "Bamberg", street_name: "Maxplatz", plz: "96047")

    expect(Verifications::CreateXML).to receive(:create_verification_request).with(kind_of(Integer), "1234")
    expect(Verifications::CreateXML).not_to receive(:create_verification_letter)

    register_with_listed(address)

    expect(registered_user).to have_attributes(registered_address_id: address.id, city_name: "Bamberg",
                                               street_name: "Maxplatz", plz: 96_047)
  end

  it "sends a code by letter to someone who picks an address outside Bamberg" do
    address = create(:registered_address, city_name: "Hallstadt", plz: "96103")

    expect(Verifications::CreateXML).not_to receive(:create_verification_request)
    expect(Verifications::CreateXML).to receive(:create_verification_letter).with(an_instance_of(User))

    register_with_listed(address)

    expect(registered_user.bam_letter_verification_code).to be_between(11_111_111, 99_999_999)
  end

  it "sends a code by letter when a Bamberg address is typed instead of picked from the list" do
    create(:registered_address, city_name: "Bamberg", plz: "96047")

    expect(Verifications::CreateXML).not_to receive(:create_verification_request)
    expect(Verifications::CreateXML).to receive(:create_verification_letter)

    post user_registration_path, params: registration_params.deep_merge(
      user: { city_name: "Bamberg", plz: "96047", street_name: "Maxplatz", street_number: "1" }
    ).merge(form_registered_address_city_id: "0", form_registered_address_street_id: "0",
            form_registered_address_id: "0")

    expect(registered_user).to have_attributes(registered_address_id: nil, city_name: "Bamberg")
  end
end
