require "rails_helper"

describe "Budgets in the projekt management", type: :request do
  let(:budget) { create(:budget) }

  def manager_of(projekt)
    create(:projekt_manager_assignment, :manage, projekt: projekt).projekt_manager.user
  end

  it "refuses to publish a drafting budget of another project" do
    login_as(manager_of(create(:projekt)))

    patch publish_projekt_management_budget_path(budget)

    expect(budget.reload).to be_drafting
  end

  it "publishes a drafting budget of the manager's own project" do
    login_as(manager_of(budget.projekt))

    patch publish_projekt_management_budget_path(budget)

    expect(budget.reload).not_to be_drafting
  end
end
