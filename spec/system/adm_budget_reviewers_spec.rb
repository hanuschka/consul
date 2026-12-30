require "rails_helper"

describe "Assigning reviewers in the list of budget proposals", type: :system do
  let(:budget) { create(:budget, :with_heading) }
  let(:projekt_phase) { budget.projekt_phase }
  let(:anna) { create(:valuator, description: "Anna from the parks office") }
  let!(:investments) do
    Array.new(12) do |n|
      create(:budget_investment, heading: budget.heading, title: "Proposal number #{n + 1}")
    end
  end

  before do
    budget.valuators << anna
    login_as(create(:administrator).user)
    page.current_window.resize_to(1400, 900)
    visit budget_investments_adm_projekts_phase_path(projekt_phase)
  end

  after { page.current_window.resize_to(1200, 800) }

  def text_of(key, **)
    I18n.t("adm.projekts.budget_reviewers.#{key}", **)
  end

  def row_box(investment)
    find("input.adm-table-select[value='#{investment.id}']")
  end

  def reviewers_of(investment)
    "#reviewers_budget_investment_#{investment.id}"
  end

  def assign_anna
    find(".adm-selection-bar .kern-btn").click
    within("dialog[open]") do
      check anna.description
      find("button[type=submit]").click
    end
    expect(page).to have_no_css "dialog[open]"
  end

  it "assigns a reviewer to one proposal without leaving the list" do
    investment = investments.last
    find("#{reviewers_of(investment)} + a").click

    within("dialog[open]") do
      expect(page).to have_content investment.title
      check anna.description
      find("button[type=submit]").click
    end

    expect(page).to have_css reviewers_of(investment), text: anna.description
    expect(page).to have_no_css "dialog[open]"
    expect(investment.reload.valuators).to eq [anna]

    find("#{reviewers_of(investment)} + a").click
    within("dialog[open]") { expect(page).to have_checked_field anna.description }
  end

  it "keeps the selection from page to page and clears it after the assignment" do
    expect(page).to have_no_css ".adm-selection-bar"
    row_box(investments.last).check
    find("nav a", text: "2", exact_text: true).click
    expect(page).to have_css "input.adm-table-select[value='#{investments.first.id}']"
    row_box(investments.first).check
    expect(page).to have_content text_of(:selected, count: 2)

    assign_anna

    expect(page).to have_css reviewers_of(investments.first), text: anna.description
    expect(page).to have_no_css ".adm-selection-bar"
    expect(Budget::Investment.all.select { |investment| investment.valuators.any? })
      .to contain_exactly(investments.first, investments.last)
  end

  it "assigns to all results of the list, beyond the page on the screen" do
    find("thead input.adm-table-select").check
    expect(page).to have_content text_of(:selected, count: 10)
    click_button text_of(:select_all, count: 12)
    expect(page).to have_content text_of(:selected, count: 12)

    assign_anna

    expect(page).to have_css reviewers_of(investments.last), text: anna.description
    expect(Budget::ValuatorAssignment.where(valuator: anna).count).to eq 12
  end
end
