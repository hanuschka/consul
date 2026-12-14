require "rails_helper"
require Rails.root.join("db/migrate/20261207151645_strip_access_tokens_from_users_auth_image_link")

describe StripAccessTokensFromUsersAuthImageLink do
  it "removes the access token from stored picture links and keeps their other parameters" do
    picture_url = "https://graph.facebook.com/v5.0/1/picture"
    token_only = create(:user, auth_image_link: "#{picture_url}?access_token=erika-token")
    token_last = create(:user, auth_image_link: "#{picture_url}?type=large&access_token=erika-token")

    ActiveRecord::Migration.suppress_messages { described_class.new.up }

    expect(token_only.reload.auth_image_link).to eq picture_url
    expect(token_last.reload.auth_image_link).to eq "#{picture_url}?type=large"
  end
end
