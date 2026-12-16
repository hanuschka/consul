require "rails_helper"

describe "The list of a phase tab where the sidebar shows nothing", type: :system do
  let(:projekt_phase) { create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 10.days.from_now) }
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading || create(:budget_heading, group: create(:budget_group, budget: budget)) }
  let!(:investment) do
    create(:budget_investment, heading: heading, title: "A bench by the pond", feasibility: "feasible",
                               valuation_finished: true, selected: true)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def visit_phase
    visit page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id)
    expect(page).to have_css("#footer-content .flex-layout > .main-column", text: "A bench by the pond")
  end

  def layout
    "#footer-content .flex-layout:has(> .sidebar)"
  end

  # How much of the row the list takes.
  def list_share
    page.evaluate_script(<<~JS)
      (function() {
        var row = document.querySelector("#footer-content .flex-layout:has(> .sidebar)");
        return row.querySelector(":scope > .main-column").getBoundingClientRect().width /
          row.getBoundingClientRect().width;
      })()
    JS
  end

  it "keeps the list as wide as beside a sidebar card while the sidebar has nothing to show" do
    open_step("balloting")
    login_as(create(:user, :verified))
    visit_phase
    share_beside_card = list_share

    open_step("reviewing")
    visit_phase

    expect(page).to have_css("#{layout}.-sidebar-empty")
    expect(list_share).to be < 0.9
    expect(list_share).to be_within(0.02).of(share_beside_card)
  end

  context "on a phone" do
    before { page.driver.browser.manage.window.resize_to(375, 800) }
    after { page.driver.browser.manage.window.resize_to(1200, 800) }

    it "lets the list take the whole width while the sidebar has nothing to show" do
      open_step("reviewing")
      login_as(create(:user, :verified))

      visit_phase

      expect(page).to have_css("#{layout}.-sidebar-empty")
      expect(list_share).to be > 0.98
    end
  end

  it "keeps the sidebar where it shows a card" do
    open_step("balloting")
    login_as(create(:user, :verified))

    visit_phase

    expect(page).to have_css("#{layout} > .sidebar .sidebar-card", visible: :visible)
    expect(page).to have_no_css("#{layout}.-sidebar-empty")
    expect(list_share).to be < 0.9
  end

  it "keeps the sidebar for the administration and the width of the list in the user view of the studio" do
    open_step("reviewing")
    login_as(create(:administrator).user)

    visit_phase

    expect(page).to have_css("#{layout} > .sidebar .js-studio-hide-on-preview", visible: :visible)
    expect(page).to have_no_css("#{layout}.-sidebar-empty")

    find(".js-user-view-button").click

    expect(page).to have_css("body.-preview-mode")
    expect(page).to have_css("#{layout}.-sidebar-empty")
    expect(list_share).to be < 0.9

    find(".js-admin-view-button").click

    expect(page).to have_no_css("#{layout}.-sidebar-empty")
  end
end
