require "rails_helper"

describe Pages::Projekts::BudgetsTabComponent, type: :component, controller: ApplicationController do
  let(:budget) { create(:budget_phase, active: true).reload.budget }
  let(:user) { create(:user) }

  before { allow(vc_test_controller).to receive(:current_user).and_return(user) }

  it "keeps its own heading where no head of a phase stands above it" do
    render_inline(described_class.new(budget, nil, user))

    expect(page).to have_css(".jumbo-budget h2", text: budget.current_phase.name)
  end

  it "leaves its own heading out below the head of a phase" do
    render_inline(described_class.new(budget, nil, user, head: false))

    expect(page).to have_no_css(".jumbo-budget")
    expect(page).to have_no_css("h2")
  end

  describe "while the vote runs" do
    let(:ballot) { Budget::Ballot.create!(user: user, budget: budget) }

    before do
      budget.phases.where.not(kind: "balloting").update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
      budget.phases.where(kind: "balloting").update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    end

    it "shows the status of the ballot and a sheet with the own votes below the head of a phase" do
      render_inline(described_class.new(budget, ballot, user, head: false, investment_ids: [1, 2]))

      expect(page).to have_css("#ballot_status.ballot-status")
      expect(page).to have_css("#ballot_status_live.dt-sr[aria-live='polite']", visible: :all)
      expect(page).to have_css("dialog#ballot_sheet.shared-modal.ballot-sheet[aria-labelledby='ballot_sheet_title']",
                               visible: :all)
      expect(page).to have_css("#ballot_sheet #ballot_sheet_title",
                               text: I18n.t("custom.budgets.ballot_status.mine.title"), visible: :all)
      expect(page).to have_css("#ballot_sheet button.js-shared-modal-close" \
                               "[aria-label='#{I18n.t("custom.budgets.ballot_status.mine.close")}']",
                               visible: :all)
      expect(page).to have_css("#ballot_sheet #ballot_sheet_list .ballot-mine", visible: :all)
      expect(page).to have_no_css(".sticky-ballot-progress-bar")
      expect(page).to have_no_css("#progress_bar")
    end

    it "keeps the old bar where no head of a phase stands above it" do
      render_inline(described_class.new(budget, ballot, user))

      expect(page).to have_css(".sticky-ballot-progress-bar #progress_bar")
      expect(page).to have_no_css("#ballot_status")
      expect(page).to have_no_css("#ballot_sheet", visible: :all)
    end

    it "shows no status to whoever has no ballot" do
      render_inline(described_class.new(budget, nil, user, head: false))

      expect(page).to have_no_css("#ballot_status")
      expect(page).to have_no_css("#ballot_sheet", visible: :all)
    end
  end
end
