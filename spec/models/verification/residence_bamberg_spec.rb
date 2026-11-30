require "rails_helper"

describe Verification::Residence, "in Bamberg" do
  let(:user) { create(:user) }
  let(:personal_data) do
    { user: user, first_name: "Erika", last_name: "Muster", gender: "female", date_of_birth: Date.new(1980, 5, 1),
      document_type: "card", document_last_digits: "1234",
      terms_data_storage: "1", terms_data_protection: "1", terms_general: "1" }
  end

  before do
    set_setting("feature.melderegister", nil)
    set_setting("extra_fields.verification.check_documents", nil)
  end

  def residence_at_listed(address)
    described_class.new(personal_data.merge(
      registered_address_id: address.id,
      form_registered_address_city_id: address.registered_address_city_id.to_s,
      form_registered_address_street_id: address.registered_address_street_id.to_s,
      form_registered_address_id: address.id.to_s
    ))
  end

  def residence_at_typed_address
    described_class.new(personal_data.merge(city_name: "Hallstadt", plz: "96103",
                                            street_name: "Hauptstraße", street_number: "3"))
  end

  it "asks the register when a citizen verifies from the account with a Bamberg address from the list" do
    address = create(:registered_address, city_name: "Bamberg", street_name: "Maxplatz", plz: "96047")

    expect(Verifications::CreateXML).to receive(:create_verification_request).with(user.id, "1234")

    residence_at_listed(address).save

    expect(user.reload).to have_attributes(first_name: "Erika", city_name: "Bamberg", plz: 96_047,
                                           street_name: "Maxplatz", verified_at: nil)
  end

  it "gives everyone else a code and sends it by letter" do
    expect(Verifications::CreateXML).to receive(:create_verification_letter).with(user)

    residence_at_typed_address.save

    expect(user.reload.bam_letter_verification_code).to be_between(11_111_111, 99_999_999)
  end

  it "keeps a code that was already sent" do
    user.update_column(:bam_letter_verification_code, 12_345_678)
    allow(Verifications::CreateXML).to receive(:create_verification_letter)

    residence_at_typed_address.save

    expect(user.reload.bam_letter_verification_code).to eq 12_345_678
  end

  it "writes nothing when data is missing" do
    expect(Verifications::CreateXML).not_to receive(:create_verification_letter)
    expect(Verifications::CreateXML).not_to receive(:create_verification_request)

    expect(described_class.new(personal_data.merge(first_name: nil)).save).to be false
  end
end
