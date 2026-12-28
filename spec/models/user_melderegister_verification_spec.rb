require "rails_helper"

describe User, "melderegister verification" do
  let(:complete_data) do
    { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1),
      city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5" }
  end

  def register_answers(found:)
    allow_any_instance_of(RemoteCensusApi).to receive(:call)
      .and_return(instance_double(RemoteCensusApi::Response, valid?: found))
  end

  before do
    set_setting("extra_fields.registration.extended", nil)
    set_setting("feature.melderegister", "active")
  end

  describe "right after registration" do
    it "verifies the user at once when the register finds them" do
      register_answers(found: true)

      expect(create(:user, **complete_data)).to be_level_three_verified
    end

    it "keeps the account but leaves it unverified when the register does not find them" do
      register_answers(found: false)

      user = create(:user, **complete_data)

      expect(user).to be_persisted
      expect(user.reload.verified_at).to be_nil
    end

    it "keeps the account but leaves it unverified when the register cannot be reached" do
      allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise(RemoteCensusApi::Unavailable)

      user = create(:user, **complete_data)

      expect(user).to be_persisted
      expect(user.reload.verified_at).to be_nil
    end

    it "does not ask the register when the data is incomplete" do
      expect_any_instance_of(RemoteCensusApi).not_to receive(:call)

      user = create(:user, **complete_data.merge(street_name: nil))

      expect(user.reload.verified_at).to be_nil
    end

    it "does not ask the register when the setting is off" do
      set_setting("feature.melderegister", nil)
      expect_any_instance_of(RemoteCensusApi).not_to receive(:call)

      expect(create(:user, **complete_data).reload.verified_at).to be_nil
    end

    it "sends the address from the uploaded list rather than a typed one" do
      address = create(:registered_address, street_name: "Bahnhofstraße", plz: "53721", city_name: "Siegburg")

      expect_any_instance_of(RemoteCensusApi).to receive(:call)
        .with(hash_including(street_name: "Bahnhofstraße", plz: "53721", city_name: "Siegburg"))
        .and_return(instance_double(RemoteCensusApi::Response, valid?: true))

      create(:user, **complete_data.merge(registered_address_id: address.id))
    end

    it "does not verify when another verified account is the same person" do
      register_answers(found: true)
      create(:user, **complete_data, email: "erste@example.org")

      second = create(:user, **complete_data, email: "zweite@example.org")

      expect(second.reload.verified_at).to be_nil
    end
  end

  describe "checking again" do
    it "removes the verification and notifies the user when the register no longer finds them" do
      register_answers(found: true)
      user = create(:user, **complete_data)
      register_answers(found: false)

      expect(NotificationServices::UserReverificationFailedNotifier).to receive(:call).with(user.id)

      user.reverify!

      expect(user.reload.verified_at).to be_nil
    end

    it "keeps the verification when the register still finds them" do
      register_answers(found: true)
      user = create(:user, **complete_data)

      user.reverify!

      expect(user.reload).to be_level_three_verified
    end
  end

  it "keeps the verification and sends nothing when the register cannot be reached for the re-check" do
    register_answers(found: true)
    user = create(:user, **complete_data)
    allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise(RemoteCensusApi::Unavailable)

    expect(NotificationServices::UserReverificationFailedNotifier).not_to receive(:call)
    expect { user.reverify! }.to raise_error(RemoteCensusApi::Unavailable)

    expect(user.reload).to be_level_three_verified
  end

  describe "nightly re-check" do
    def verified_user(verified_since:, flagged:)
      create(:user, :verified).tap do |user|
        user.update_columns(verified_at: verified_since, reverify: flagged)
      end
    end

    it "picks users verified more than six months ago and flagged by an admin" do
      due = verified_user(verified_since: 7.months.ago, flagged: true)
      verified_user(verified_since: 5.months.ago, flagged: true)
      verified_user(verified_since: 7.months.ago, flagged: false)

      expect(User.to_reverify).to contain_exactly(due)
    end
  end
end
