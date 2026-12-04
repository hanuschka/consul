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

  it "asks for something to save" do
    entry = form({})

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [I18n.t("custom.account.missing_data.errors.blank")]
  end
end
