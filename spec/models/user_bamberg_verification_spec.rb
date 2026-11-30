require "rails_helper"

describe User, "Bamberg verification" do
  before { set_setting("feature.melderegister", nil) }

  describe "who counts as a Bamberg citizen" do
    it "is someone whose address was picked from the Bamberg address list" do
      address = create(:registered_address, city_name: "Bamberg")

      expect(create(:user, registered_address: address)).to be_citizen
    end

    it "is not someone whose listed address lies outside Bamberg" do
      address = create(:registered_address, city_name: "Hallstadt")

      expect(create(:user, registered_address: address)).not_to be_citizen
    end

    it "is not someone who typed Bamberg as their town" do
      expect(create(:user, city_name: "Bamberg", plz: "96047")).not_to be_citizen
    end

    it "is someone marked as a citizen whatever their address" do
      expect(create(:user, location: "citizen")).to be_citizen
    end
  end

  describe "changing personal data after verification" do
    let(:user) do
      create(:user, :verified, first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1),
                               plz: "96047").tap { |user| user.update_column(:unique_stamp, user.prepare_unique_stamp) }
    end

    {
      first_name: "Erica",
      last_name: "Mustermann",
      date_of_birth: Date.new(1980, 5, 2),
      plz: "96049"
    }.each do |field, new_value|
      it "removes the verification when the #{field} changes" do
        user.update!(field => new_value)

        expect(user.reload).to have_attributes(verified_at: nil, unique_stamp: nil)
      end
    end

    it "keeps the verification when only the email changes" do
      user.update!(email: "neu@example.org")

      expect(user.reload.verified_at).to be_present
    end

    it "keeps a verification made by letter code, which has no stamp, when the name changes" do
      user.update_column(:unique_stamp, nil)

      user.update!(first_name: "Erica")

      expect(user.reload.verified_at).to be_present
    end
  end
end
