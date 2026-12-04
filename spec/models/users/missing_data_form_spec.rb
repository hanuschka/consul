require "rails_helper"

describe Users::MissingDataForm do
  let(:user) { create(:user) }

  def form(attributes)
    described_class.new(attributes.merge(user: user))
  end

  it "fills in the postcode with its area and the date of birth" do
    area = create(:geozone, postal_codes: "80331, 80333")

    expect(form(plz: "80331", birth_day: "27", birth_month: "3", birth_year: "1985").save).to be true

    user.reload
    expect(user.plz).to eq 80331
    expect(user.geozone).to eq area
    expect(user.date_of_birth.to_date).to eq Date.new(1985, 3, 27)
  end

  it "leaves alone what the account already has" do
    user.update_columns(plz: 10115, date_of_birth: Time.zone.local(1970, 1, 1))

    # A second tab that is out of date: nothing is written, the page reloads to what is true.
    expect(form(plz: "80331", birth_day: "27", birth_month: "3", birth_year: "1985").save).to be true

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

  it "takes no date that does not exist, lies ahead or is incomplete" do
    [%w[31 2 1985], [Date.current.day.to_s, Date.current.month.to_s, (Date.current.year + 1).to_s], ["27", "", "1985"]].each do |day, month, year|
      entry = form(birth_day: day, birth_month: month, birth_year: year)

      expect(entry.save).to be false
      expect(entry.errors.map(&:message)).to eq [I18n.t("custom.account.missing_data.errors.date")]
    end

    expect(user.reload.date_of_birth).to be_nil
  end

  it "takes nobody younger than the platform allows" do
    entry = form(birth_day: "1", birth_month: "1", birth_year: (Date.current.year - 5).to_s)

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [I18n.t("verification.residence.new.error_not_allowed_age")]
  end

  it "asks for something to save" do
    entry = form({})

    expect(entry.save).to be false
    expect(entry.errors.map(&:message)).to eq [I18n.t("custom.account.missing_data.errors.blank")]
  end
end
