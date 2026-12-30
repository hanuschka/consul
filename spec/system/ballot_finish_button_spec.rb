require "rails_helper"

# Every vote in a budget is saved at once. The button "Finish voting" tells a citizen that nothing
# more is to do; the votes stay changeable until the vote ends.
describe "Finishing the vote in a budget", type: :system do
  let(:projekt_phase) do
    create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 10.days.from_now)
  end
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading }
  let(:user) { create(:user, :verified) }
  let(:ballot) { Budget::Ballot.find_or_create_by!(user: user, budget: budget) }
  let(:finish_button) { I18n.t("custom.budgets.ballot_status.finish.button") }
  let(:dialog) { "dialog#ballot_finished[open]" }
  let(:investments) do
    ["Fruit trees", "A bench by the pond", "A swing"].map do |title|
      create(:budget_investment, heading: heading, title: title, price: 1_000, selected: true,
                                 feasibility: "feasible", valuation_finished: true)
    end
  end

  before do
    budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: "balloting").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, "balloting")
    heading.update!(price: 40_000)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by).and_return(nil)
    switch_button("active")
    investments
    login_as(user)
  end

  def switch_button(value)
    projekt_phase.settings.find_by!(key: "feature.resource.show_ballot_finish_button").update!(value: value)
  end

  def choose(*chosen)
    chosen.each { |investment| ballot.add_investment(investment) }
  end

  def visit_phase
    visit page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id)
    expect(page).to have_css("#ballot_status")
  end

  def confirmed_titles
    page.all("#{dialog} .ballot-mine--title").map(&:text)
  end

  it "confirms the chosen proposals, also after one was taken back" do
    choose(investments[0], investments[1])
    visit_phase

    within(".ballot-mine-card") { click_button finish_button }

    expect(page).to have_css(dialog)
    expect(confirmed_titles).to eq ["Fruit trees", "A bench by the pond"]
    expect(page.evaluate_script("document.activeElement.id")).to eq "ballot_finished_title"

    within(dialog) { click_button I18n.t("custom.budgets.ballot_status.finish.done") }
    expect(page).to have_no_css(dialog)
    expect(page.evaluate_script("document.activeElement.className")).to include "js-ballot-finish"

    within(".ballot-mine-card") do
      click_button I18n.t("custom.budgets.ballot_status.mine.remove", title: "Fruit trees")
      expect(page).to have_no_css(".ballot-mine--title", text: "Fruit trees")
      click_button finish_button
    end

    expect(page).to have_css(dialog)
    expect(confirmed_titles).to eq ["A bench by the pond"]
    expect(ballot.reload.investments).to eq [investments[1]]
    expect(investments[1].reload.ballot_lines_count).to eq 1
  end

  it "shows no button before a proposal is chosen and shows it right after the first vote" do
    visit_phase

    expect(page).to have_css(".ballot-mine-card .ballot-mine--empty")
    expect(page).to have_no_button(finish_button)

    first("#footer-content .js-support-button").click

    within(".ballot-mine-card") { expect(page).to have_button(finish_button) }
  end

  it "changes nothing while the setting is off" do
    switch_button("")
    choose(investments[0])

    visit_phase

    expect(page).to have_css(".ballot-mine-card .ballot-mine--title", text: "Fruit trees")
    expect(page).to have_no_button(finish_button, visible: :all)
    expect(page).to have_no_css("#ballot_finished", visible: :all)
  end

  context "on a phone" do
    before { page.driver.browser.manage.window.resize_to(375, 800) }
    after { page.driver.browser.manage.window.resize_to(1200, 800) }

    it "opens from the sheet of the own votes and closes back to the list" do
      choose(investments[0], investments[1])
      visit_phase

      find(".ballot-status--mine").click
      within("dialog#ballot_sheet[open]") { click_button finish_button }

      expect(page).to have_css(dialog)
      expect(page).to have_no_css("dialog#ballot_sheet[open]")
      expect(confirmed_titles).to eq ["Fruit trees", "A bench by the pond"]

      within(dialog) { click_button I18n.t("custom.budgets.ballot_status.finish.done") }

      expect(page).to have_no_css("dialog[open]")
      expect(page).to have_no_css("html.is-shared-modal-open")
    end
  end
end
