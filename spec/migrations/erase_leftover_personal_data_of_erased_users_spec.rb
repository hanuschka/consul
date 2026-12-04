require "rails_helper"
require Rails.root.join("db/migrate/20261118085906_erase_leftover_personal_data_of_erased_users")

describe EraseLeftoverPersonalDataOfErasedUsers do
  let(:leftover_data) do
    {
      first_name: "Lena", last_name: "Vogt", date_of_birth: Date.new(1990, 5, 1), gender: "female",
      street_name: "Marienplatz", street_number: "1", plz: 80331, city_name: "München",
      document_type: "1", document_number: "12345678Z", document_last_digits: "678Z",
      current_sign_in_ip: "203.0.113.7", last_sign_in_ip: "203.0.113.8"
    }
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  def erased_user_with_leftovers(**extra)
    create(:user).tap do |user|
      user.update_columns(**leftover_data, unique_stamp: "lena_vogt_1990_05_01_80331",
                          erased_at: 1.year.ago, username: nil, email: nil, **extra)
    end
  end

  it "removes the personal data an account erased in the past still holds" do
    user = erased_user_with_leftovers

    migrate

    user.reload
    (leftover_data.keys - [:document_number]).each do |attribute|
      expect(user.public_send(attribute)).to be_nil, "#{attribute} is still stored"
    end
    expect(user.unique_stamp).to eq User.erased_identifier("lena_vogt_1990_05_01_80331")
    expect(user.document_number).to eq User.erased_document_identifier("12345678Z", "1")
  end

  it "also cleans an erased account that is hidden because it was blocked" do
    user = erased_user_with_leftovers(hidden_at: 1.month.ago)

    migrate

    expect(User.with_hidden.find(user.id).first_name).to be_nil
  end

  it "also removes the columns a client branch lists as personal data" do
    allow(User).to receive(:client_erased_personal_data).and_return(%i[last_stork_level])
    user = erased_user_with_leftovers(last_stork_level: "4")

    migrate

    expect(user.reload.last_stork_level).to be_nil
  end

  it "does not hash the digests again when it runs a second time" do
    user = erased_user_with_leftovers

    migrate
    digests = user.reload.slice(:unique_stamp, :document_number)
    migrate

    expect(user.reload.slice(:unique_stamp, :document_number)).to eq digests
  end

  it "leaves accounts that are not erased alone" do
    active = create(:user, first_name: "Max", last_name: "Muster")

    migrate

    expect(active.reload).to have_attributes(first_name: "Max", last_name: "Muster")
  end
end
