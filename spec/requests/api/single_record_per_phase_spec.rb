require "rails_helper"
require_relative "../../shared/api_client_helper"

describe "API create on phases that hold a single record", type: :request do
  include ApiClientHelper

  let(:api_client) { create_api_client }
  let(:headers) { { "Authorization" => "Bearer #{api_client.access_token}", "Content-Type" => "application/json" } }
  let(:projekt) { Projekt.create!(name: "Projekt") }

  def body
    JSON.parse(response.body)
  end

  describe "formular phases" do
    let(:phase) { ProjektPhase::FormularPhase.create!(projekt: projekt) }

    it "returns the formular the phase already has instead of adding a second one" do
      existing = phase.formular

      post "/api/projekt_phases/#{phase.id}/formulars", headers: headers, params: {}.to_json

      expect(response).to have_http_status(:ok)
      expect(body.dig("data", "formular", "id")).to eq existing.id
      expect(Formular.where(projekt_phase_id: phase.id).count).to eq 1
    end

    it "creates the formular of a phase that has none" do
      phase.formular.destroy!

      post "/api/projekt_phases/#{phase.id}/formulars", headers: headers, params: {}.to_json

      expect(response).to have_http_status(:created)
      expect(Formular.where(projekt_phase_id: phase.id).count).to eq 1
    end
  end

  describe "budget phases" do
    let(:phase) { ProjektPhase::BudgetPhase.create!(projekt: projekt) }

    it "refuses a second budget and keeps the one the phase has" do
      existing = phase.reload.budget

      post "/api/projekt_phases/#{phase.id}/budgets", headers: headers,
                                                      params: { budget: { name: "Zweites Budget" } }.to_json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(body.dig("error", "messages")).to be_present
      expect(Budget.where(projekt_phase_id: phase.id).pluck(:id)).to eq [existing.id]
    end
  end

  describe "voting phases" do
    let(:phase) { ProjektPhase::VotingPhase.create!(projekt: projekt) }

    it "refuses a second poll and keeps the one the phase has" do
      existing = phase.reload.poll

      post "/api/projekt_phases/#{phase.id}/polls", headers: headers,
                                                    params: { poll: { name: "Zweite Abstimmung" } }.to_json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(body.dig("error", "messages").first).to include "/api/polls/#{existing.id}"
      expect(Poll.where(projekt_phase_id: phase.id).pluck(:id)).to eq [existing.id]
    end

    it "shows a question created on the phase's poll in the Fragen tab in /adm" do
      admin = create(:administrator).user
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

      get "/api/projekt_phases/#{phase.id}/polls", headers: headers
      poll_id = body["data"]["polls"].first["id"]

      post "/api/polls/#{poll_id}/questions", headers: headers, params: {
        question: { translations_attributes: [{ locale: "de", title: "Wie soll der Platz heißen?" }] }
      }.to_json
      expect(response).to have_http_status(:created)

      login_as(admin)
      get poll_questions_adm_projekts_phase_path(phase)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include "Wie soll der Platz heißen?"
    end
  end
end
