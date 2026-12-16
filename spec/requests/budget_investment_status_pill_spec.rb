require "rails_helper"

describe "The status of the investments in the budget phase of a projekt page", type: :request do
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:page) { projekt_phase.projekt.page }
  let(:html) { Capybara.string(response.body) }
  let(:submitted) { I18n.t("custom.budgets.investments.statuses.card.submitted") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    budget.phases.where.not(kind: "accepting")
          .update_all(starts_at: 1.year.from_now, ends_at: 2.years.from_now)
    budget.phases.where(kind: "accepting").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update!(phase: "accepting")
  end

  it "shows the status on the card also where all investments stand at the same step" do
    create(:budget_investment, budget: budget, heading: budget.heading, title: "Ein Trinkbrunnen")

    get projekt_phase_footer_tab_page_path(page, projekt_phase), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Ein Trinkbrunnen")
    expect(response.body).to include("resource-item--pill")
    expect(response.body).to include(submitted)
  end
end
