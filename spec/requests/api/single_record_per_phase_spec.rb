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
end
