require "rails_helper"
require_relative "../shared/api_client_helper"

describe "Assignment fields stay internal", type: :request do
  include ApiClientHelper

  let(:investment) { create(:budget_investment) }
  let(:budget) { investment.budget }

  before do
    field = create(:budget_assignment_field, budget: budget, name: "Secretfield",
                                             value_names: %w[Secretvalue])
    investment.update_field_assignments({ field.id.to_s => field.values.first.id.to_s })
  end

  def expect_nothing_internal(text)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include text
    expect(response.body).not_to match(/secretfield|secretvalue|assignment_field|field_assignment/i)
  end

  it "keeps them off the public page of the proposal" do
    get budget_investment_path(budget, investment)

    expect_nothing_internal(investment.title)
  end

  it "keeps them out of the public API" do
    headers = { "Authorization" => "Bearer #{create_api_client.access_token}" }

    get "/api/budgets/#{budget.id}", headers: headers
    expect_nothing_internal(budget.id.to_s)

    get "/api/budget_investments/#{investment.id}", headers: headers
    expect_nothing_internal(investment.title)
  end
end
