require "rails_helper"
require Rails.root.join("db/migrate/20261207161752_strip_oauth_tokens_from_identities_auth_data")

describe StripOauthTokensFromIdentitiesAuthData do
  it "removes the tokens from the stored login data and keeps the rest" do
    identity = Identity.create!(
      user: create(:user),
      provider: "twitter",
      uid: "uid-erika",
      auth_data: {
        provider: "twitter",
        info: { name: "Erika" },
        credentials: { token: "erika-token", secret: "erika-secret" },
        extra: { access_token: { token: "erika-token", consumer: { secret: "app-secret" }}, raw_info: { id: 1 }}
      }
    )

    ActiveRecord::Migration.suppress_messages { described_class.new.up }

    expect(identity.reload.auth_data).to eq(
      "provider" => "twitter", "info" => { "name" => "Erika" }, "extra" => { "raw_info" => { "id" => 1 }}
    )
  end
end
