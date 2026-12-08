require "rails_helper"

describe VerificationServices::UsersReverifier do
  it "does nothing while the melderegister setting is off" do
    set_setting("feature.melderegister", nil)
    create(:user, :verified).update_columns(verified_at: 7.months.ago, reverify: true)

    expect_any_instance_of(User).not_to receive(:reverify!)

    VerificationServices::UsersReverifier.call
  end
end
