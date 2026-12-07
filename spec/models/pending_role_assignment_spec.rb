require "rails_helper"

describe PendingRoleAssignment do
  it "stores the email address in lower case without surrounding spaces" do
    invitation = PendingRoleAssignment.create!(email: "  Chefin@Stadt.Example ", role_type: "Administrator")

    expect(invitation.email).to eq("chefin@stadt.example")
  end

  it "grants the role and removes itself once fulfilled" do
    user = create(:user)
    invitation = PendingRoleAssignment.create!(email: user.email, role_type: "ProjektManager")

    invitation.fulfill!(user)

    expect(ProjektManager.exists?(user_id: user.id)).to be true
    expect(PendingRoleAssignment.exists?(invitation.id)).to be false
  end
end
