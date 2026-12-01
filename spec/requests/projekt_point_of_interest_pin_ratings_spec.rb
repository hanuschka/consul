require "rails_helper"

describe "Rating a point-of-interest pin", type: :request do
  let(:phase) do
    create(:point_of_interest_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
      .tap { |phase| phase.projekt.update!(activated: true) }
  end
  let(:pin) do
    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), created_by_staff: true, title: "Rats-Apotheke",
      map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }
    )
  end
  let(:user) { create(:user) }

  def set_phase_setting(key, value)
    phase.settings.find_by!(key: key).update!(value: value)
  end

  def rate(value)
    post rating_projekt_point_of_interest_pin_path(pin), params: { value: value }, as: :json
    response.parsed_body
  end

  def withdraw
    delete rating_projekt_point_of_interest_pin_path(pin), as: :json
    response.parsed_body
  end

  def problem_text(key)
    I18n.t("custom.projekt_phases.permission_problem.votes_component.#{key}")
  end

  def popup_data
    get json_data_projekt_point_of_interest_pin_path(pin), as: :json
    response.parsed_body
  end

  before { set_phase_setting("feature.general.pin_ratings", "active") }

  context "as a signed-in participant" do
    before { sign_in user }

    it "rates, changes and withdraws, answering with the new counts" do
      expect(rate("up")).to include("up" => 1, "down" => 0, "mine" => "up", "can_rate" => true)
      expect(rate("down")).to include("up" => 0, "down" => 1, "mine" => "down")
      expect(withdraw).to include("up" => 0, "down" => 0, "mine" => nil)
      expect(response).to have_http_status(:ok)
    end

    it "keeps one rating per participant" do
      rate("up")
      rate("up")

      expect(Vote.where(votable: pin, voter: user).count).to eq 1
    end

    it "rates where citizens may not set pins" do
      set_phase_setting("feature.general.users_can_create_pins", "")

      expect(rate("up")).to include("up" => 1)
    end

    it "rejects an unknown value" do
      rate("maybe")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Vote.where(votable: pin).count).to eq 0
    end

    it "rejects thumbs down when only thumbs up is offered" do
      set_phase_setting("feature.general.pin_ratings_up_only", "active")

      data = rate("down")

      expect(response).to have_http_status(:unprocessable_entity)
      expect(data).to include("up_only" => true, "down" => nil)
      expect(Vote.where(votable: pin).count).to eq 0
    end

    it "does not take ratings when they are switched off" do
      set_phase_setting("feature.general.pin_ratings", "")

      rate("up")

      expect(response).to have_http_status(:not_found)
      expect(Vote.where(votable: pin).count).to eq 0
    end

    it "does not take ratings after the phase has ended and says why" do
      phase.update!(start_date: 1.week.ago, end_date: 2.days.ago)

      data = rate("up")

      expect(response).to have_http_status(:forbidden)
      expect(data).to include("can_rate" => false)
      expect(data["reason_html"]).to eq problem_text("shared.phase_expired")
      expect(Vote.where(votable: pin).count).to eq 0
    end

    it "does not let organisations rate" do
      Organization.create!(user: user, name: "Familienverein", responsible_name: "Anna Muster")

      data = rate("up")

      expect(response).to have_http_status(:forbidden)
      expect(data["reason_html"]).to eq problem_text("point_of_interest_phase.organization")
    end
  end

  context "without signing in" do
    it "does not take the rating and links to the sign-in page" do
      data = rate("up")

      expect(response).to have_http_status(:forbidden)
      expect(data["reason_html"]).to include(new_user_session_path)
      expect(Vote.where(votable: pin).count).to eq 0
    end

    it "lets a guest rate when the phase allows guests" do
      InvisibleCaptcha.timestamp_enabled = false
      phase.update!(user_status: "guest")
      post users_registrations_create_guest_path,
           headers: { "HTTP_USER_AGENT" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Firefox/130.0" }

      expect(rate("up")).to include("up" => 1, "mine" => "up")
      expect(Vote.find_by(votable: pin).voter).to be_guest
    ensure
      InvisibleCaptcha.timestamp_enabled = true
    end
  end

  it "has every reason text in English as well" do
    scope = "custom.projekt_phases.permission_problem.votes_component.shared"
    keys = I18n.t(scope, locale: :de).keys

    # Without fallbacks: an English page must not show a German sentence.
    missing = keys.reject { |key| I18n.backend.send(:lookup, :en, "#{scope}.#{key}") }

    expect(missing).to be_empty
  end

  describe "popup data" do
    it "carries the rating with counts, own rating and where to send it" do
      pin.rate!(create(:user), "up")
      pin.rate!(user, "down")
      sign_in user

      expect(popup_data["rating"]).to include(
        "url" => rating_projekt_point_of_interest_pin_path(pin), "up" => 1, "down" => 1,
        "mine" => "down", "up_only" => false, "can_rate" => true, "reason_html" => nil
      )
    end

    it "carries no rating when ratings are switched off" do
      set_phase_setting("feature.general.pin_ratings", "")

      expect(popup_data).not_to have_key("rating")
    end

    it "hides thumbs down when only thumbs up is offered" do
      pin.rate!(user, "down")
      set_phase_setting("feature.general.pin_ratings_up_only", "active")
      sign_in user

      expect(popup_data["rating"]).to include("up" => 0, "down" => nil, "mine" => nil, "up_only" => true)
    end

    it "tells a visitor to sign in" do
      rating = popup_data["rating"]

      expect(rating["can_rate"]).to be false
      expect(rating["reason_html"]).to include(new_user_session_path)
    end
  end
end
