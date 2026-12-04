require "rails_helper"

describe ProjektPhase, "#missing_user_data_fields" do
  let(:phase) { create(:poll).projekt_phase }
  let(:user) { create(:user) }

  it "asks for nothing where the phase restricts nothing" do
    expect(phase.missing_user_data_fields(user)).to eq []
    expect(phase.missing_user_data_fields(nil)).to eq []
  end

  it "asks for the date of birth of an age range and the postcode of an area" do
    phase.update!(geozone_restricted: "only_geozones", age_restriction: create(:age_range))

    expect(phase.missing_user_data_fields(user)).to eq %i[date_of_birth plz]
  end

  it "asks only for what the account has left empty" do
    phase.update!(geozone_restricted: "only_citizens", age_restriction: create(:age_range))
    user.update_columns(plz: 80331)

    expect(phase.missing_user_data_fields(user)).to eq %i[date_of_birth]
  end
end
