require "rails_helper"

describe Users::MissingDataForm do
  let(:user) { create(:user) }

  def form(attributes)
    described_class.new(attributes.merge(user: user))
  end

  it "fills in the postcode with its area and the date of birth" do
    area = create(:geozone, postal_codes: "80331, 80333")

    expect(form(plz: "80331", birth_date: "27.03.1985").save).to be true

    user.reload
    expect(user.plz).to eq 80331
    expect(user.geozone).to eq area
    expect(user.date_of_birth.to_date).to eq Date.new(1985, 3, 27)
  end

  it "leaves alone what the account already has" do
    user.update_columns(plz: 10115, date_of_birth: Time.zone.local(1970, 1, 1))

    # A second tab that is out of date: nothing is written, the page reloads to what is true.
    expect(form(plz: "80331", birth_date: "27.03.1985").save).to be true

    user.reload
    expect(user.plz).to eq 10115
    expect(user.date_of_birth.to_date).to eq Date.new(1970, 1, 1)
  end

  it "fills in one field without the other" do
    expect(form(plz: "80331").save).to be true
    expect(user.reload.plz).to eq 80331
    expect(user.date_of_birth).to be_nil
  end

  it "takes no postcode that is not five digits" do
    entry = form(plz: "8033")

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [I18n.t("custom.account.missing_data.errors.plz")]
    expect(user.reload.plz).to be_nil
  end

  it "reads the date as people write it" do
    ["27.03.1985", "27.3.1985", "27 3 1985", "27/03/1985", "27-3-1985", "27031985", "1985-03-27", " 27.03.1985 "].each do |text|
      user.update_columns(date_of_birth: nil)

      expect(form(birth_date: text).save).to be true
      expect(user.reload.date_of_birth.to_date).to eq Date.new(1985, 3, 27)
    end
  end

  it "takes no date that does not exist, lies ahead or is incomplete" do
    ["31.02.1985", "1.1.#{Date.current.year + 1}", "27.03.", "27.3.85", "2703198", "morgen"].each do |text|
      entry = form(birth_date: text)

      expect(entry.save).to be false
      expect(entry.errors.map(&:message)).to eq [I18n.t("custom.account.missing_data.errors.date")]
    end

    expect(user.reload.date_of_birth).to be_nil
  end

  it "takes nobody younger than the platform allows" do
    entry = form(birth_date: "1.1.#{Date.current.year - 5}")

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [I18n.t("verification.residence.new.error_not_allowed_age")]
  end

  it "fills in the name and the address" do
    entry = form(first_name: " Anna ", last_name: "Beispiel", street_name: "Am  Markt", street_number: "7",
                 city_name: "Musterstadt")

    expect(entry.save).to be true

    user.reload
    expect([user.first_name, user.last_name]).to eq %w[Anna Beispiel]
    expect([user.street_name, user.street_number, user.street_number_extension]).to eq ["Am Markt", "7", nil]
    expect(user.city_name).to eq "Musterstadt"
  end

  it "keeps the addition of a house number apart" do
    expect(form(street_number: "12 a").save).to be true

    expect([user.reload.street_number, user.street_number_extension]).to eq %w[12 a]
  end

  it "leaves a name and an address that are there" do
    user.update_columns(first_name: "Anna", street_name: "Weg")

    expect(form(first_name: "Eve", last_name: "Beispiel", street_name: "Gasse").save).to be true

    user.reload
    expect([user.first_name, user.last_name, user.street_name]).to eq %w[Anna Beispiel Weg]
  end

  it "asks for something to save" do
    entry = form({})

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [I18n.t("custom.account.missing_data.errors.blank")]
  end

  it "leaves the postcode and the date of birth of a verified account to the verification" do
    user.update_columns(verified_at: Time.current, plz: nil, date_of_birth: nil)
    entry = form(plz: "80331", birth_date: "27.03.1985", first_name: "Anna")

    expect(entry.save).to be true

    user.reload
    expect(user.plz).to be_nil
    expect(user.date_of_birth).to be_nil
    expect(user.first_name).to eq "Anna"
    expect(described_class.fillable?(user, :plz)).to be false
    expect(described_class.fillable?(user, :street_name)).to be user.street_name.blank?
  end

  it "passes on what the account itself refuses" do
    user.update_columns(first_name: nil)
    allow(user).to receive(:update) do
      user.errors.add(:first_name, "ist zu kurz")
      false
    end
    entry = form(first_name: "A")

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [user.errors.full_messages.first]
  end
end
