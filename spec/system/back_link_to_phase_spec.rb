require "rails_helper"

# Citizens compare many proposals before they vote: back from a proposal they stand at the phase
# again, not at the top of the project page.
describe "Back from an entry to its phase", type: :system do
  let(:projekt_phase) do
    create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 10.days.from_now)
  end
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading || create(:budget_heading, group: create(:budget_group, budget: budget)) }
  let(:projekt_page) { projekt_phase.projekt.page }
  let(:back_link) { "a.dt-back-link" }

  before do
    3.times do |index|
      create(:budget_investment, heading: heading, title: "Bench number #{index}", feasibility: "feasible",
                                 valuation_finished: true, selected: true)
    end
    projekt_page.update!(content: "<div style='height: 2500px'>About the project</div>")
    login_as(create(:user, :verified))
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def open_entry
    within("#footer-content") { click_link "Bench number 1", match: :first }
    expect(page).to have_css(back_link)
  end

  def edge_of(selector, edge)
    box = "document.querySelector(#{selector.to_json}).getBoundingClientRect()"
    page.evaluate_script("Math.round(#{box}.#{edge})")
  end

  def top_of(selector)
    edge_of(selector, "top")
  end

  def menu_bottom
    edge_of(".js-sticky-header", "bottom")
  end

  # The phase starts right below the fixed menu, nothing of it hidden behind.
  def expect_to_stand_at_the_phase
    expect(page).to have_css("#footer-content", text: "Bench number 1")
    sleep 0.6

    expect(top_of("#footer-content")).to be_between(menu_bottom, menu_bottom + 160)
  end

  %w[valuating publishing_prices balloting].each do |kind|
    it "leads to the phase in the step #{kind}" do
      open_step(kind)
      visit page_path(projekt_page.slug)
      open_entry

      find(back_link).click

      expect_to_stand_at_the_phase
    end
  end

  it "leads to the phase with several phases on the page" do
    create(:comment_phase, projekt: projekt_phase.projekt, active: true)
    open_step("balloting")
    visit page_path(projekt_page.slug, projekt_phase_id: projekt_phase.id)
    open_entry

    find(back_link).click

    expect(page).to have_css("#footer-content", text: "Bench number 1")
    sleep 0.6
    expect(top_of("#filter-subnav")).to be_between(menu_bottom, menu_bottom + 60)
  end

  it "stays at the phase while content above it loads late" do
    open_step("balloting")
    visit page_path(projekt_page.slug, projekt_phase_id: projekt_phase.id, anchor: "filter-subnav")
    expect(page).to have_css("#footer-content", text: "Bench number 1")

    page.execute_script(<<~JS)
      document.head.insertAdjacentHTML("beforeend", "<style>* { overflow-anchor: none !important }</style>");
      App.HashScroll.initialize();
      document.getElementById("projekt-particapation")
        .insertAdjacentHTML("beforebegin", "<div style='height: 800px'>A late picture</div>");
    JS

    expect_to_stand_at_the_phase
  end

  it "no longer moves the page once the visitor uses it" do
    open_step("balloting")
    visit page_path(projekt_page.slug)
    open_entry
    find(back_link).click
    expect_to_stand_at_the_phase

    page.execute_script("window.scrollTo(0, 300)")
    page.execute_script("document.getElementById('footer-content').style.paddingBottom = '900px'")
    sleep 0.5

    expect(page.evaluate_script("Math.round(window.scrollY)")).to eq 300
  end

  it "returns to the entry in the list with the back button of the browser" do
    open_step("balloting")
    visit page_path(projekt_page.slug)
    link = within("#footer-content") { find_link("Bench number 1", match: :first) }
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", link)
    sleep 0.3
    before = page.evaluate_script("Math.round(window.scrollY)")
    link.click
    expect(page).to have_css(back_link)

    page.go_back

    expect(page).to have_css("#footer-content", text: "Bench number 1")
    sleep 0.6
    expect(page.evaluate_script("Math.round(window.scrollY)")).to be_within(20).of(before)
  end

  context "on a phone" do
    before { page.driver.browser.manage.window.resize_to(375, 800) }
    after { page.driver.browser.manage.window.resize_to(1200, 800) }

    it "leads to the phase" do
      open_step("balloting")
      visit page_path(projekt_page.slug)
      open_entry

      find(back_link).click

      expect_to_stand_at_the_phase
    end
  end
end
