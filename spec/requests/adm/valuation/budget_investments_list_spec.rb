require "rails_helper"

describe "Budget-Begutachtung in /adm", type: :request do
  let(:valuator) { create(:valuator) }
  let!(:assigned) { create(:budget_investment, title: "Neue Radwege am Fluss") }
  let!(:unassigned) { create(:budget_investment, title: "Mehr Bänke im Stadtpark", budget: assigned.budget) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    set_setting("process.budgets", "true")
    Budget::ValuatorAssignment.create!(investment: assigned, valuator: valuator)
  end

  it "lists a proposal to the reviewer assigned to it, without any visibility mark" do
    login_as(valuator.user)

    get adm_valuation_root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Neue Radwege am Fluss")
    expect(response.body).not_to include("Mehr Bänke im Stadtpark")
  end

  it "lists every proposal of a running budget to an administrator" do
    login_as(create(:administrator).user)

    get adm_valuation_root_path

    expect(response.body).to include("Neue Radwege am Fluss", "Mehr Bänke im Stadtpark")
  end
end
