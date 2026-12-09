require "rails_helper"
require_relative "../../shared/api_client_helper"

describe "API map locations sent with coordinates only", type: :request do
  include ApiClientHelper

  let(:api_client) { create_api_client }
  let(:headers) { { "Authorization" => "Bearer #{api_client.access_token}", "Content-Type" => "application/json" } }
  let(:status) { DeficiencyReport::Status.create!(title: "Open", color: "red", icon: "hourglass-start") }
  let(:category) { DeficiencyReport::Category.create!(name: "Road", color: "blue", icon: "road") }

  def pin_of(record)
    record.reload.map_location.features_json_data["features"].map { |feature| feature.dig("geometry", "coordinates") }
  end

  def create_report(map_location_attributes)
    post "/api/deficiency_reports", headers: headers, params: {
      deficiency_report: {
        deficiency_report_category_id: category.id,
        deficiency_report_status_id: status.id,
        title: "Schlagloch in der Hauptstraße",
        map_location_attributes: map_location_attributes
      }
    }.to_json

    expect(response).to have_http_status(:created)
    DeficiencyReport.find(JSON.parse(response.body).dig("data", "deficiency_report", "id"))
  end

  describe "deficiency reports" do
    it "puts a pin on the map at the coordinates sent" do
      report = create_report(latitude: 49.79, longitude: 9.93, zoom: 14)

      expect(pin_of(report)).to eq [[9.93, 49.79]]
    end

    it "moves the pin when new coordinates are sent" do
      report = create_report(latitude: 49.79, longitude: 9.93)

      patch "/api/deficiency_reports/#{report.id}", headers: headers,
            params: { deficiency_report: { map_location_attributes: { latitude: 49.8, longitude: 9.95 } } }.to_json

      expect(response).to have_http_status(:ok)
      expect(pin_of(report)).to eq [[9.95, 49.8]]
    end

    it "keeps the features sent along with the coordinates" do
      features = {
        "type" => "FeatureCollection",
        "features" => [{ "type" => "Feature", "properties" => {},
                         "geometry" => { "type" => "Point", "coordinates" => [9.9, 49.7] } }]
      }

      report = create_report(latitude: 49.79, longitude: 9.93, features: features)

      expect(pin_of(report)).to eq [[9.9, 49.7]]
    end
  end

  describe "proposals" do
    let(:phase) { create(:proposal_phase) }

    it "puts a pin on the map at the coordinates sent" do
      post "/api/projekt_phases/#{phase.id}/proposals", headers: headers, params: {
        proposal: {
          title: "Mehr Bänke im Stadtpark",
          summary: "Bänke für alle",
          description: "Im Stadtpark fehlen Sitzgelegenheiten.",
          resource_terms: "1",
          map_location_attributes: { latitude: 49.79, longitude: 9.93 }
        }
      }.to_json

      expect(response).to have_http_status(:created)
      proposal = Proposal.find(JSON.parse(response.body).dig("data", "proposal", "id"))
      expect(pin_of(proposal)).to eq [[9.93, 49.79]]
    end
  end
end
