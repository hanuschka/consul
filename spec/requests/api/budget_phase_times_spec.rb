require "rails_helper"
require_relative "../../shared/api_client_helper"

describe "Budget phase times over the API", type: :request do
  include ApiClientHelper

  let(:projekt_phase) { create(:budget_phase) }
  let(:budget) { projekt_phase.reload.budget }
  let(:headers) { { "Authorization" => "Bearer #{create_api_client.access_token}" } }
  let(:day) { Time.zone.local(2027, 3, 10) }
  let(:prices) { budget.phases.publishing_prices }

  before do
    budget.phases.where.not(kind: %w[publishing_prices balloting]).update_all(enabled: false)
    prices.update_columns(starts_at: day, ends_at: day + 3.days)
    budget.phases.balloting.update_columns(starts_at: day + 3.days, ends_at: day + 9.days)
  end

  it "takes and returns a time of day for one phase" do
    patch "/api/budget_phases/#{prices.id}",
          params: { budget_phase: { starts_at: "2027-03-10T10:00", ends_at: "2027-03-10T12:00" }},
          headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    returned = response.parsed_body.dig("data", "budget_phase")
    expect(Time.zone.parse(returned["starts_at"])).to eq day + 10.hours
    expect(Time.zone.parse(returned["ends_at"])).to eq day + 12.hours
    expect(prices.reload).to have_attributes(starts_at: day + 10.hours, ends_at: day + 12.hours)
  end

  it "takes a time of day for several phases at once" do
    patch "/api/budgets/#{budget.id}/budget_phases/bulk_update",
          params: { budget_phases: [
            { kind: "publishing_prices", starts_at: "2027-03-10T10:00", ends_at: "2027-03-10T12:00" },
            { kind: "balloting", starts_at: "2027-03-10T12:00", ends_at: "2027-03-19" }
          ] },
          headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    expect(prices.reload.ends_at).to eq day + 12.hours
    expect(budget.phases.balloting.reload).to have_attributes(starts_at: day + 12.hours,
                                                              ends_at: day + 9.days)
  end

  it "takes a date for several phases as midnight here" do
    patch "/api/budgets/#{budget.id}/budget_phases/bulk_update",
          params: { budget_phases: [{ kind: "balloting", ends_at: "2027-03-20" }] },
          headers: headers, as: :json

    expect(budget.phases.balloting.reload.ends_at).to eq day + 10.days
  end

  it "names the phase that is current at this minute on a proposal" do
    budget.update_columns(phase: "publishing_prices")
    prices.update_columns(ends_at: day + 12.hours)
    budget.phases.balloting.update_columns(starts_at: day + 12.hours)
    investment = create(:budget_investment, heading: budget.heading)

    travel_to(day + 12.hours + 5.minutes) do
      get "/api/budget_investments/#{investment.id}", headers: headers
    end

    expect(response.body).to include('"phase":"balloting"')
  end
end
