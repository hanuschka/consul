require "rails_helper"
require Rails.root.join("db/migrate/20261202090000_add_ratings_to_projekt_point_of_interest_pins")

describe AddRatingsToProjektPointOfInterestPins do
  let(:migration) { AddRatingsToProjektPointOfInterestPins.new }
  let(:keys) { AddRatingsToProjektPointOfInterestPins::SETTINGS }

  def run(method)
    ActiveRecord::Migration.suppress_messages { migration.public_send(method) }
  end

  it "adds both rating settings to existing point-of-interest phases once, switched off" do
    phase = create(:point_of_interest_phase)
    other_phase = create(:proposal_phase)
    ProjektPhaseSetting.where(key: keys).delete_all

    2.times { run(:add_rating_settings) }

    expect(phase.settings.where(key: keys).pluck(:key, :value)).to match_array(keys.map { |key| [key, ""] })
    expect(other_phase.settings.where(key: keys)).to be_empty
  end

  it "adds rating counters starting at zero" do
    columns = ProjektPointOfInterestPin.columns_hash

    %w[cached_votes_total cached_votes_up cached_votes_down].each do |name|
      expect(columns[name]&.default).to eq "0"
    end
  end
end
