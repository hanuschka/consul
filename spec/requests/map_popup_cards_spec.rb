require "rails_helper"

# The card a map popup shows (MapPopupCardsHelper): every module answers with the same shape.
describe "Card in the popup data of a map marker", type: :request do
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end

  def card(path)
    get path, as: :json

    expect(response).to have_http_status(:ok)
    response.parsed_body["card"]
  end

  describe "of a proposal" do
    let(:proposal) do
      create(:proposal, projekt_phase: projekt_phase, title: "Bench <b>by the</b> river",
                        description: "<p>Shade <b>and</b> water.</p><p>For everybody.</p>")
    end

    it "names the entry, its project and its author, with texts as typed" do
      data = card(json_data_proposal_path(proposal))

      expect(data).to include(
        "type" => "proposal", "id" => proposal.id, "title" => "Bench <b>by the</b> river",
        "text" => "Shade and water. For everybody.",
        "more_label" => I18n.t("custom.map.popup.more"),
        "more_short_label" => I18n.t("custom.map.popup.more_short"),
        "close_label" => I18n.t("custom.map.popup.close")
      )
      expect(data["url"]).to start_with("/proposals/#{proposal.id}")
      expect(data["eyebrow"]["text"]).to be_present
      expect(data["author"]).to include("name" => proposal.author_name)
      expect(data["author"].keys - %w[name date]).to be_empty
      expect(data).not_to have_key("image")
      expect(data).not_to have_key("pills")
    end

    it "sends a visitor who wants to support to the reason instead" do
      vote = card(json_data_proposal_path(proposal))["vote"]

      expect(vote).to include("kind" => "support", "up" => 0, "interactive" => true, "can_vote" => false,
                              "transport" => "script",
                              "refresh_url" => json_data_proposal_path(proposal))
      expect(vote["reason_html"]).to include(new_user_session_path)
      expect(vote["urls"].keys).to contain_exactly("up", "undo")
      expect(vote["labels"]).to include("back", "reason", "failed", "up", "up_text")
    end

    it "lets somebody who may take part support and take the support back" do
      user = create(:user, :verified)
      sign_in(user)

      vote = card(json_data_proposal_path(proposal))["vote"]

      expect(vote).to include("can_vote" => true)
      expect(vote).not_to have_key("reason_html")
      expect(vote).not_to have_key("mine")

      proposal.register_vote(user, "yes")

      expect(card(json_data_proposal_path(proposal))["vote"]).to include("mine" => "up", "up" => 1)
    end

    describe "the name of the support" do
      it "is the text of the support button of the phase, as on the tile of the list" do
        projekt_phase.update!(support_button_text: "Count me in")

        label = card(json_data_proposal_path(proposal))["vote"]["labels"]["up"]

        expect(label).to start_with("Count me in. ")
      end

      it "is the standard text in a phase without a text of its own" do
        label = card(json_data_proposal_path(proposal))["vote"]["labels"]["up"]

        expect(label).to start_with("#{I18n.t("custom.map.popup.vote.support")}. ")
      end

      it "offers to take the support back once it is given" do
        projekt_phase.update!(support_button_text: "Count me in")
        user = create(:user, :verified)
        proposal.register_vote(user, "yes")
        sign_in(user)

        label = card(json_data_proposal_path(proposal))["vote"]["labels"]["up"]

        expect(label).to start_with("#{I18n.t("custom.shared.support.unsupport_title")}. ")
      end
    end
  end

  describe "of a deficiency report" do
    let(:report) { create(:deficiency_report, title: "Broken lamp") }

    before { Setting["process.deficiency_reports"] = "active" }

    it "shows the day it was reported and links to the report" do
      data = card(json_data_deficiency_report_path(report))

      expect(data).to include("type" => "deficiency_report", "title" => "Broken lamp",
                              "url" => deficiency_report_path(report))
      expect(data["rows"].first["text"]).to eq(
        I18n.t("custom.map.popup.reported_on", date: I18n.l(report.created_at, format: :date_only))
      )
    end

    it "shows nothing of a report that still waits for its acceptance" do
      Setting["deficiency_reports.admin_acceptance_required"] = true
      report.update_columns(admin_accepted: false)

      get json_data_deficiency_report_path(report), headers: { "Accept" => "application/json" }

      expect(response).not_to have_http_status(:ok)
      expect(response.body).not_to include("Broken lamp")
    end
  end

  describe "of a budget investment" do
    let(:investment) { create(:budget_investment, title: "New swing") }

    it "links to the investment and offers no support" do
      data = card("/investments/#{investment.id}/json_data")

      expect(data).to include("type" => "investment", "title" => "New swing",
                              "url" => budget_investment_path(investment.budget, investment))
      expect(data).not_to have_key("vote")
    end
  end

  describe "of a project" do
    let(:projekt) { projekt_phase.projekt }

    it "shows its duration as a pill and leads to its page" do
      data = card("/projekts/#{projekt.id}/json_data")

      expect(data).to include("type" => "projekt", "id" => projekt.id)
      expect(data["url"]).to be_present
      expect(data["pills"].first).to include("icon" => "clock")
      expect(data["pills"].first["text"]).to be_present
      expect(data).not_to have_key("vote")
    end

    it "shows nothing of a project the visitor may not see" do
      projekt.update!(activated: false)

      get "/projekts/#{projekt.id}/json_data", headers: { "Accept" => "application/json" }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "of a point of interest" do
    let(:phase) do
      create(:point_of_interest_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
        .tap { |phase| phase.projekt.update!(activated: true) }
    end
    let(:category) do
      ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                             color: "#004a83", icon: "baby")
    end

    def create_pin(**attributes)
      phase.projekt_point_of_interest_pins.create!(
        { author: create(:user), projekt_point_of_interest_category: category,
          map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }}.merge(attributes)
      )
    end

    it "has no page of its own and shows all of its text" do
      pin = create_pin(title: "Rats-Apotheke", address: "Markt 2, 07743 Jena",
                       description: "Am Tresen fragen.", created_by_staff: true)

      data = card(json_data_projekt_point_of_interest_pin_path(pin))

      expect(data).to include("type" => "point_of_interest", "title" => "Rats-Apotheke",
                              "text" => "Am Tresen fragen.", "text_full" => true)
      expect(data["eyebrow"]).to include("text" => "Wickelort", "icon" => "baby", "color" => "#004a83")
      expect(data["rows"]).to contain_exactly(
        include("icon" => "map-marker-alt", "text" => "Markt 2, 07743 Jena")
      )
      expect(data).not_to have_key("url")
      expect(data).not_to have_key("more_label")
      expect(data).not_to have_key("vote")
    end

    it "calls a pin without a title by its category" do
      data = card(json_data_projekt_point_of_interest_pin_path(create_pin))

      expect(data["title"]).to eq "Wickelort"
      expect(data).not_to have_key("eyebrow")
      expect(data).not_to have_key("rows")
    end

    it "carries the thumbs where the phase offers them, and offers the sign-in only to visitors" do
      phase.settings.find_by!(key: "feature.general.pin_ratings").update!(value: "active")
      pin = create_pin

      vote = card(json_data_projekt_point_of_interest_pin_path(pin))["vote"]

      expect(vote).to include("kind" => "rating", "up" => 0, "down" => 0, "can_vote" => false,
                              "transport" => "json", "sign_in_url" => new_user_session_path)
      expect(vote["urls"].keys).to contain_exactly("up", "down", "undo")

      sign_in(create(:user))
      phase.update!(start_date: 2.weeks.ago, end_date: 1.day.ago)

      vote = card(json_data_projekt_point_of_interest_pin_path(pin))["vote"]

      expect(vote).to include("can_vote" => false)
      expect(vote["reason_html"]).to be_present
      expect(vote).not_to have_key("sign_in_url")
    end
  end

  # A popup without an image wears a low band in its place (App.MapPopupCard.hasBand). A card
  # says so where it has no place for an image at all: there the popup starts with its text.
  describe "the place of the image" do
    it "is kept by every card that can carry an image" do
      proposal = create(:proposal, projekt_phase: projekt_phase)

      expect(card(json_data_proposal_path(proposal))).not_to have_key("image_area")
    end

    it "is given up by a pin of the Masterportal, which never has an image" do
      pin = MasterportalPin.create!(
        projekt_phase: projekt_phase, endpoint_url: "https://geo.example.org/oaf", collection_id: "wickelorte",
        external_id: "WO-1", title: "Rats-Apotheke", latitude: 50.928, longitude: 11.589
      )

      expect(card(json_data_masterportal_pin_path(pin))).to include("type" => "masterportal_pin",
                                                                      "image_area" => "none")
    end
  end
end
