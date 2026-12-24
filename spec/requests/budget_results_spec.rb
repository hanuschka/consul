require "rails_helper"

describe "Budget results page", type: :request do
  it "answers not found instead of failing" do
    budget = create(:budget)

    get budget_results_path(budget)

    expect(response).to have_http_status(:not_found)
  end
end
