require "rails_helper"
require Rails.root.join("db/migrate/20261201150000_add_details_to_projekt_point_of_interest_pins")

describe AddDetailsToProjektPointOfInterestPins do
  let(:phase) { create(:point_of_interest_phase) }
  let(:migration) { AddDetailsToProjektPointOfInterestPins.new }

  def pin(author: create(:user), **attributes)
    phase.projekt_point_of_interest_pins.create!(
      { author: author, map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }}
        .merge(attributes)
    ).tap { |created| created.update_column(:created_by_staff, false) }
  end

  def run(method)
    ActiveRecord::Migration.suppress_messages { migration.public_send(method) }
  end

  describe "#backfill_created_by_staff" do
    # User.system memoizes its record; an earlier example's system user is gone
    # after that example's rollback.
    before { User.instance_variable_set(:@system_user, nil) }

    it "marks pins from the API, the Masterportal, the system user and with a description as staff pins" do
      api_pin = pin(external_source: "stadtportal", external_id: "A-1")
      masterportal_pin = pin.tap { |created| created.update_column(:masterportal_pin_id, 4711) }
      system_pin = pin(author: User.system)
      described_pin = pin(description: "Stadtbibliothek")
      service_user = create(:user)
      ApiClient.create!(name: "Stadtportal", access_level: "admin", use_system_user: false,
                        service_user_email: service_user.email)
      service_user_pin = pin(author: service_user)
      citizen_pin = pin

      run(:backfill_created_by_staff)

      staff = [api_pin, masterportal_pin, system_pin, described_pin, service_user_pin]
      expect(staff.map { |record| record.reload.created_by_staff }).to all(be true)
      expect(citizen_pin.reload.created_by_staff).to be false
    end
  end

  describe "#add_short_text_setting" do
    it "gives every point-of-interest phase the short text setting, switched off" do
      phase.settings.where(key: "feature.general.users_can_add_pin_short_text").delete_all

      run(:add_short_text_setting)

      setting = phase.settings.find_by(key: "feature.general.users_can_add_pin_short_text")
      expect(setting.value).to eq ""
    end

    it "keeps a value that is already set" do
      phase.settings.find_or_initialize_by(key: "feature.general.users_can_add_pin_short_text")
           .update!(value: "active")

      run(:add_short_text_setting)

      expect(phase.settings.where(key: "feature.general.users_can_add_pin_short_text").pluck(:value))
        .to eq ["active"]
    end
  end
end
