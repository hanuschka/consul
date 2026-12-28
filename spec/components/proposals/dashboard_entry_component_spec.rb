require "rails_helper"

# The slim row that names an entry and leads to it. A working group belongs to a proposal
# or to a budget investment, so the row serves both.
describe Proposals::DashboardEntryComponent do
  include Rails.application.routes.url_helpers

  it "leads to a proposal and says when it was handed in" do
    proposal = create(:proposal, title: "Shade at the playground", published_at: Time.zone.local(2026, 12, 3, 9))

    render_inline described_class.new(proposal)

    row = page.find("a.dt-dashboard-entry")
    expect(row[:href]).to eq(proposal_path(proposal))
    expect(row).to have_css(".dt-dashboard-entry--title", text: "Shade at the playground")
    expect(row).to have_css(".dt-dashboard-entry--meta",
                            text: I18n.t("custom.proposals.dashboard.entry.submitted", date: "03.12.2026"))
    expect(row).to have_css(".dt-dashboard-entry--thumb i.fa-lightbulb")
  end

  it "leads to a budget investment with the sign of the budget" do
    investment = create(:budget_investment, title: "New benches")

    render_inline described_class.new(investment)

    row = page.find("a.dt-dashboard-entry")
    expect(row[:href]).to eq(budget_investment_path(investment.budget_id, investment))
    expect(row).to have_css(".dt-dashboard-entry--title", text: "New benches")
    expect(row).to have_css(".dt-dashboard-entry--meta", text: I18n.l(investment.created_at.to_date, format: :date_only))
    expect(row).to have_css(".dt-dashboard-entry--thumb i.fa-euro-sign")
  end
end
