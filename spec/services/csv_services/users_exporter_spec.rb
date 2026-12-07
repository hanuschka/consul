require "rails_helper"

describe CsvServices::UsersExporter do
  let(:user) { create(:user, username: "erika", email: "erika@example.org") }

  def export(*users)
    CSV.parse(described_class.call(users), col_sep: ";", headers: true)
  end

  it "has a fixed set of columns" do
    expect(export(user).headers).to eq [
      "Id", "Username", "Email", "Vorname", "Nachname",
      "Stadt", "Adresse", "Postleitzahl",
      "Dokument", "Dokument (4 letzten Ziffern)",
      "Nutzer angelegt am", "letzter Login am",
      "Geschlecht", "Geburtsdatum", "Rollen", "Unique Stamp", "Verifiziert am", "Reverifizieren"
    ]
  end

  it "exports the name, the email address and the address" do
    user.update_columns(first_name: "Erika", last_name: "Mustermann", city_name: "Musterstadt",
                        street_name: "Hauptstraße", street_number: "5", plz: 12345)

    row = export(user).first

    expect(row["Id"]).to eq user.id.to_s
    expect(row["Username"]).to eq "erika"
    expect(row["Email"]).to eq "erika@example.org"
    expect(row["Vorname"]).to eq "Erika"
    expect(row["Nachname"]).to eq "Mustermann"
    expect(row["Stadt"]).to eq "Musterstadt"
    expect(row["Adresse"]).to eq "Hauptstraße 5"
    expect(row["Postleitzahl"]).to eq "12345"
  end

  it "exports the document type with the last digits only, the gender and the date of birth" do
    user.update_columns(document_type: "1", document_last_digits: "678Z", gender: "female",
                        date_of_birth: Time.zone.local(1964, 8, 12, 12))

    row = export(user).first

    expect(row["Dokument"]).to eq "1"
    expect(row["Dokument (4 letzten Ziffern)"]).to eq "678Z"
    expect(row["Geschlecht"]).to eq I18n.t("custom.devise_views.users.gender.female")
    expect(row["Geburtsdatum"]).to eq "12.08.1964"
  end

  it "guards a document that starts like a spreadsheet formula" do
    user.update_columns(document_type: "=1", document_last_digits: "=A1")

    row = export(user).first

    expect(row["Dokument"]).to eq "^1"
    expect(row["Dokument (4 letzten Ziffern)"]).to eq "^A1"
  end

  it "exports when the account was created, last used and verified" do
    user.update_columns(current_sign_in_at: Time.zone.local(2026, 11, 20, 12),
                        verified_at: Time.zone.local(2026, 3, 1, 12))

    row = export(user).first

    expect(row["Nutzer angelegt am"]).to eq user.created_at.strftime("%d.%m.%Y")
    expect(row["letzter Login am"]).to eq "20.11.2026"
    expect(row["Verifiziert am"]).to eq "01.03.2026"
  end

  it "shows the day the account was created for a user who never signed in" do
    expect(export(user).first["letzter Login am"]).to eq user.created_at.strftime("%d.%m.%Y")
  end

  it "names the roles of an administrator and leaves them empty for a citizen" do
    admin = create(:administrator).user

    rows = export(admin, user)

    expect(rows[0]["Rollen"]).to eq "admin"
    expect(rows[1]["Rollen"]).to be_blank
  end

  it "exports the unique stamp, but not for an erased account" do
    user.update_columns(unique_stamp: "stamp-erika")
    erased = create(:user)
    erased.update_columns(unique_stamp: "stamp-erased", erased_at: Time.current)

    rows = export(user, erased)

    expect(rows[0]["Unique Stamp"]).to eq "stamp-erika"
    expect(rows[1]["Unique Stamp"]).to be_blank
  end

  it "says whether the user has to be verified again" do
    again = create(:user)
    again.update_columns(reverify: true)
    done = create(:user)
    done.update_columns(reverify: false)

    rows = export(again, done)

    expect(rows[0]["Reverifizieren"]).to eq I18n.t("shared.yes")
    expect(rows[1]["Reverifizieren"]).to eq I18n.t("shared.no")
  end

  it "guards a name that starts like a spreadsheet formula" do
    user.update_columns(first_name: "=SUM(A1:A9)")

    expect(export(user).first["Vorname"]).to eq "^SUM(A1:A9)"
  end
end
