require "rails_helper"

describe "The head of a budget phase on the projekt page", type: :request do
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:page) { projekt_phase.projekt.page }
  let(:html) { Capybara.string(response.body) }
  let(:step) do
    I18n.t("custom.budgets.phase_head.step", number: 7, total: 9,
                                             name: budget.phases.find_by(kind: "balloting").name)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "balloting").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.heading.update!(price: 40_000)
  end

  it "tells the step of the budget and its money in the head of the phase" do
    get page_path(page.slug, projekt_phase_id: projekt_phase.id)

    expect(response).to have_http_status(:ok)
    expect(html).to have_css(".phase-head", count: 1)
    expect(html).to have_css(".phase-head .phase-head--details .phase-head--step", text: step)
    expect(html).to have_css(".phase-head .phase-head--details .phase-head--amount", text: "40,000 Euro")
  end

  it "has no second heading of the budget below the head of the phase" do
    get page_path(page.slug, projekt_phase_id: projekt_phase.id)

    expect(html).to have_no_css("#footer-content .jumbo-budget h2")
    expect(html).to have_no_css("#footer-content h3", text: "40,000")
    expect(html).to have_css("#footer-content h2", text: budget.current_phase.name, count: 0)
  end

  it "does so as well where the tab is loaded on its own" do
    get projekt_phase_footer_tab_page_path(page, projekt_phase), xhr: true

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("phase-head--details")
    expect(response.body).to include("40,000 Euro")
    expect(response.body).not_to include("jumbo-budget budget-heading padding balloting")
  end

  it "keeps the sections of the budget in the head, for editors only while no result is public" do
    get page_path(page.slug, projekt_phase_id: projekt_phase.id)

    expect(html).to have_no_css(".phase-head--subnav")
    expect(html).to have_no_css(".projekt-phase-subnav")

    login_as(create(:administrator).user)
    get page_path(page.slug, projekt_phase_id: projekt_phase.id)
    admin_html = Capybara.string(response.body)

    expect(admin_html).to have_css(".phase-head > .phase-head--subnav > .projekt-phase-subnav.js-studio-hide-on-preview")
    expect(admin_html).to have_css(".phase-head--subnav custom-tab[for='overview'].-active")
    expect(admin_html).to have_css(".phase-head--subnav custom-tab[for='results'].js-studio-hide-on-preview")
    expect(admin_html).to have_css(".projekt-phase-subnav", count: 1)
  end
end
