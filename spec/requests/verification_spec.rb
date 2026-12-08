require "rails_helper"

describe "Account verification", type: :request do
  let(:user) { create(:user, residence_verified_at: Time.current, document_number: "12345678Z") }

  before { login_as(user) }

  it "starts with the residence check" do
    get verification_path

    expect(response).to redirect_to(new_residence_path)
  end

  [
    [:get, "/sms/new"],
    [:post, "/sms"],
    [:get, "/sms/edit"],
    [:put, "/sms"],
    [:get, "/verified_user"],
    [:get, "/email/new"],
    [:post, "/email"],
    [:get, "/email?email_verification_token=token"],
    [:get, "/letter/new"],
    [:post, "/letter"],
    [:get, "/letter"],
    [:get, "/letter/edit"],
    [:put, "/letter"]
  ].each do |verb, path|
    it "no longer offers the dropped step #{verb.upcase} #{path}" do
      expect(routed_controller(verb, path)).not_to match(%r{\Averification/})
    end
  end

  def routed_controller(verb, path)
    Rails.application.routes.recognize_path(path, method: verb)[:controller]
  rescue ActionController::RoutingError
    nil
  end
end
