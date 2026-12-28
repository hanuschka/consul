require "rails_helper"

describe "The callback URL a login service redirects back to", type: :request do
  {
    google_oauth2: "google_login",
    facebook: "facebook_login",
    twitter: "twitter_login",
    wordpress_oauth2: "wordpress_login"
  }.each do |service, setting|
    it "stays on the configured host for #{service} when the request names another host" do
      set_setting("feature.#{setting}", true)

      post public_send("user_#{service}_omniauth_authorize_path"),
           headers: { "Host" => "evil.example", "X-Forwarded-Host" => "evil.example" }

      expect(response.location).to start_with "http://test/users/auth/#{service}/callback"
    end
  end
end
