require "rails_helper"

describe Mitmachbox::ConfirmationFor do
  let(:projekt_phase) { create(:mitmachbox_phase) }

  def set_level(level)
    projekt_phase.settings
                 .find_by!(key: ProjektPhase::MitmachboxPhase::CONFIRMATION_LEVEL_KEY)
                 .update!(value: level)
    projekt_phase.reload
  end

  def confirmation_for(user)
    Mitmachbox::ConfirmationFor.call(user: user, phase: projekt_phase)
  end

  context "at the registered level" do
    it "vouches for a verified user as verified" do
      expect(confirmation_for(create(:user, :verified))).to eq("consul_verified")
    end

    it "vouches for a registered user with a confirmed e-mail as an account" do
      expect(confirmation_for(create(:user))).to eq("consul_account")
    end

    it "does not vouch for a user whose e-mail is unconfirmed" do
      expect(confirmation_for(create(:user, :unconfirmed))).to be_nil
    end
  end

  context "at the verified level" do
    before { set_level("verified") }

    it "vouches for a verified user as verified" do
      expect(confirmation_for(create(:user, :verified))).to eq("consul_verified")
    end

    it "does not vouch for a registered but unverified user" do
      expect(confirmation_for(create(:user))).to be_nil
    end
  end

  it "does not vouch for a guest" do
    expect(confirmation_for(create(:user, guest: true))).to be_nil
  end

  it "does not vouch for nobody" do
    expect(confirmation_for(nil)).to be_nil
  end
end
