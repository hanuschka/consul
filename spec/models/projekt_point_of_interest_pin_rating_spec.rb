require "rails_helper"

describe "Rating of a point-of-interest pin" do
  let(:phase) do
    create(:point_of_interest_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let(:pin) do
    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), created_by_staff: true,
      map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }
    )
  end
  let(:user) { create(:user) }

  def set_phase_setting(key, value)
    phase.settings.find_by!(key: key).update!(value: value)
    phase.reload
  end

  before { set_phase_setting("feature.general.pin_ratings", "active") }

  describe "ProjektPointOfInterestPin" do
    it "starts without ratings" do
      expect(pin.rating_counts).to eq(up: 0, down: 0)
      expect(pin.rating_for(user)).to be_nil
    end

    it "lets a participant rate, change and withdraw" do
      pin.rate!(user, "up")
      expect(pin.reload.rating_counts).to eq(up: 1, down: 0)
      expect(pin.rating_for(user)).to eq "up"

      pin.rate!(user, "down")
      expect(pin.reload.rating_counts).to eq(up: 0, down: 1)
      expect(pin.rating_for(user)).to eq "down"

      pin.withdraw_rating!(user)
      expect(pin.reload.rating_counts).to eq(up: 0, down: 0)
      expect(pin.rating_for(user)).to be_nil
    end

    it "keeps one rating per participant" do
      2.times { pin.rate!(user, "up") }
      pin.rate!(create(:user), "up")

      expect(pin.reload.rating_counts).to eq(up: 2, down: 0)
      expect(Vote.where(votable: pin, voter: user).count).to eq 1
    end

    it "rejects values other than up and down" do
      expect { pin.rate!(user, "maybe") }.to raise_error(ArgumentError)
    end

    context "with only thumbs up offered" do
      before { set_phase_setting("feature.general.pin_ratings_up_only", "active") }

      it "rejects thumbs down" do
        expect { pin.rate!(user, "down") }.to raise_error(ArgumentError)
        expect(Vote.where(votable: pin).count).to eq 0
      end

      it "keeps stored thumbs down but does not count them" do
        other = create(:user)
        set_phase_setting("feature.general.pin_ratings_up_only", "")
        pin.rate!(other, "down")
        set_phase_setting("feature.general.pin_ratings_up_only", "active")
        pin.rate!(user, "up")

        expect(pin.reload.rating_counts).to eq(up: 1, down: nil)
        expect(Vote.where(votable: pin, vote_flag: false).count).to eq 1
      end
    end

    it "counts a rating on a pin that no longer passes its validations, without touching it" do
      pin.update!(description: "a" * 200)
      pin.update_column(:created_by_staff, false)
      edited_at = pin.reload.updated_at

      pin.rate!(user, "up")

      expect(pin.reload.rating_counts).to eq(up: 1, down: 0)
      expect(pin.updated_at).to eq edited_at
    end

    # Parallel requests of one account must not add a second vote.
    it "rates and withdraws under a lock on the pin" do
      expect(pin).to receive(:with_lock).twice.and_call_original

      pin.rate!(user, "up")
      pin.withdraw_rating!(user)
    end
  end

  describe "ProjektPhase::PointOfInterestPhase" do
    it "has ratings off by default" do
      fresh = create(:point_of_interest_phase)

      expect(fresh.ratings_enabled?).to be false
      expect(fresh.ratings_up_only?).to be false
    end

    it "lets a participant rate where citizens may not set pins" do
      set_phase_setting("feature.general.users_can_create_pins", "")

      expect(phase.permission_problem(user, location: :new_button_component)).to eq :not_enabled
      expect(phase.rating_permission_problem(user)).to be_nil
    end

    it "is not limited by the pin limit" do
      set_phase_setting("option.general.max_number_of_pins_per_user", "1")
      phase.projekt_point_of_interest_pins.create!(
        author: user, map_location_attributes: { latitude: 50.9, longitude: 11.5, zoom: 15 }
      )

      expect(phase.permission_problem(user, location: :new_button_component)).to eq :max_pins_reached
      expect(phase.rating_permission_problem(user)).to be_nil
    end

    it "does not let organisations rate" do
      Organization.create!(user: user, name: "Familienverein", responsible_name: "Anna Muster")

      expect(phase.rating_permission_problem(user.reload)).to eq :organization
    end

    it "follows the phase dates" do
      phase.update!(end_date: 2.days.ago, start_date: 1.week.ago)

      expect(phase.reload.rating_permission_problem(user)).to eq :phase_expired
    end

    it "asks visitors to sign in" do
      expect(phase.rating_permission_problem(nil)).to eq :not_logged_in
    end
  end
end
