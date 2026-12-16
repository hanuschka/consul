require "rails_helper"

describe UserViewHelper do
  let(:admin) { create(:administrator).user }
  let(:citizen) { create(:user) }

  before { helper.extend(CustomNewHelper) }

  def view_as(user, user_view: false)
    allow(helper).to receive(:current_user).and_return(user)
    helper.request.cookies[CustomNewHelper::STUDIO_USER_VIEW_COOKIE] = "1" if user_view
  end

  describe "#listing_user" do
    it "is the signed-in person outside the user view" do
      view_as(admin)

      expect(helper.listing_user).to eq admin
    end

    it "is a citizen without groups in the user view of an administrator" do
      view_as(admin, user_view: true)

      expect(helper.listing_user).to be_nil
    end

    it "ignores the cookie of a citizen" do
      view_as(citizen, user_view: true)

      expect(helper.listing_user).to eq citizen
    end
  end

  describe "#listing_ability" do
    it "reads what a visitor may read in the user view" do
      view_as(admin, user_view: true)

      expect(helper.listing_ability.can?(:manage, Proposal)).to be false
    end
  end
end
