require "rails_helper"

describe CsvServices::ProjektEventRegistrationsExporter do
  let(:phase) { create(:projekt_phase, type: "ProjektPhase::EventPhase") }
  let(:event) { create(:projekt_event, projekt_phase: phase, registration_enabled: true) }

  def register(**attributes)
    registration = event.projekt_event_registrations.new(
      first_name: "Anna", last_name: "Beispiel", email: "anna@example.org", **attributes
    )
    registration.skip_email_confirmation!
    registration.save!
    registration
  end

  def column(name)
    I18n.t("custom.admin.projekt_phases.projekt_events.#{name}")
  end

  def export
    CSV.parse(described_class.call(event.projekt_event_registrations), col_sep: ";", headers: true)
  end

  it "exports the name, the email address, the status and the time of a registration" do
    registration = register

    row = export.first

    expect(row[column("registration_user")]).to eq "Anna Beispiel"
    expect(row[column("registration_email")]).to eq "anna@example.org"
    expect(row[column("registration_status")]).to eq registration.status
    expect(row[column("registration_date")]).to eq registration.created_at.strftime("%d.%m.%Y %H:%M")
  end

  it "exports the user id of a registration that belongs to an account" do
    user = create(:user)
    register(user: user)

    expect(export.first[column("registration_user_id")]).to eq user.id.to_s
  end

  it "leaves the user id empty for a registration without an account" do
    register

    expect(export.first[column("registration_user_id")]).to be_blank
  end
end
