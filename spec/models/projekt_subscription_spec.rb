require "rails_helper"

describe ProjektSubscription do
  let(:user) { create(:user, email: "sub@x.test") }
  let(:projekt) { create(:projekt) }

  describe ".follow!" do
    it "subscribes the user to the projekt" do
      ProjektSubscription.follow!(user: user, projekt: projekt)

      expect(ProjektSubscription.following?(user: user, projekt: projekt)).to be true
    end

    it "creates the recipient group of the projekt's subscribers with the first subscription" do
      expect { ProjektSubscription.follow!(user: user, projekt: projekt) }
        .to change { RecipientGroup.where(projekt_id: projekt.id).count }.from(0).to(1)

      group = RecipientGroup.find_by!(projekt_id: projekt.id)
      expect(group.name).to eq I18n.t("adm.recipient_groups.projekt_subscribers_group_name",
                                      title: projekt.title, locale: I18n.default_locale)
      expect(group.filters.map(&:kind)).to eq ["projekt_subscribers"]
      expect(group).to be_projekt_subscribers_audience
      expect(group.user_emails).to eq ["sub@x.test"]
    end

    it "creates the group only once" do
      ProjektSubscription.follow!(user: user, projekt: projekt)
      ProjektSubscription.follow!(user: create(:user), projekt: projekt)

      expect(RecipientGroup.where(projekt_id: projekt.id).count).to eq 1
    end

    it "revives a subscription that was ended" do
      ProjektSubscription.follow!(user: user, projekt: projekt)
      ProjektSubscription.unfollow!(user: user, projekt: projekt)
      ProjektSubscription.follow!(user: user, projekt: projekt)

      expect(ProjektSubscription.where(user: user, projekt: projekt).count).to eq 1
      expect(ProjektSubscription.following?(user: user, projekt: projekt)).to be true
    end
  end

  describe ".unfollow!" do
    it "keeps the entry and marks it as ended" do
      ProjektSubscription.follow!(user: user, projekt: projekt)
      ProjektSubscription.unfollow!(user: user, projekt: projekt)

      expect(ProjektSubscription.where(user: user, projekt: projekt).count).to eq 1
      expect(ProjektSubscription.following?(user: user, projekt: projekt)).to be false
    end

    it "takes the user out of the projekt's recipient group" do
      ProjektSubscription.follow!(user: user, projekt: projekt)
      ProjektSubscription.unfollow!(user: user, projekt: projekt)

      expect(RecipientGroup.find_by!(projekt_id: projekt.id).user_emails).to eq []
    end
  end
end
