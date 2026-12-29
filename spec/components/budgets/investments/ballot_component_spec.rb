require "rails_helper"

describe Budgets::Investments::BallotComponent, type: :component, controller: ApplicationController do
  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  let(:investment) { create(:budget_investment, feasibility: "feasible", selected: true) }
  let(:budget) { investment.budget }

  def render_for(user)
    sign_in(user)
    ballot = Budget::Ballot.create!(user: user, budget: budget, conditional: true)
    Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: investment.heading,
                             group: investment.group, budget: budget).save!(validate: false)

    render_inline(described_class.new(investment: investment, investment_ids: [investment.id],
                                      ballot: ballot, top_level_active_projekts: nil,
                                      top_level_archived_projekts: nil))
  end

  before { allow_any_instance_of(Budget).to receive(:balloting?).and_return(true) }

  describe "the note on a vote that waits for verification" do
    it "says the data is being checked when the voter entered it" do
      user = create(:user, first_name: "Erika", last_name: "Muster", date_of_birth: 30.years.ago,
                           city_name: "Röthenbach", plz: "90552", street_name: "Hauptstraße",
                           street_number: "1")

      render_for(user)

      expect(page).to have_content(I18n.t("custom.budgets.investments.investment.unverified_note"))
      expect(page).not_to have_link(href: "/verification")
    end

    it "links to the verification form when the voter has entered no data" do
      render_for(create(:user))

      expect(page).not_to have_content(I18n.t("custom.budgets.investments.investment.unverified_note"))
      expect(page).to have_link(I18n.t("users.verify_account"), href: "/verification")
      expect(page).to have_css(".callout.alert .fa-exclamation-triangle")
    end
  end

  describe "on the card of a list" do
    let(:user) { create(:user) }
    let(:ballot) { Budget::Ballot.create!(user: user, budget: budget) }

    def render_card(ballot: self.ballot)
      render_inline(described_class.new(investment: investment, investment_ids: [investment.id],
                                        ballot: ballot, top_level_active_projekts: nil,
                                        top_level_archived_projekts: nil, card: true))
    end

    def words(key, **options)
      I18n.t("custom.shared.cast_vote.#{key}", **options)
    end

    before do
      budget.phases.update_all(enabled: true, starts_at: 2.months.ago, ends_at: 1.month.ago)
      budget.phases.find_by(kind: "balloting").update_columns(starts_at: 1.day.ago, ends_at: 1.month.from_now)
      budget.update_columns(phase: "balloting")
      investment.update_columns(price: 12_000)
      allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by).and_return(nil)
      sign_in(user)
    end

    it "puts the price above the button and the votes into it" do
      render_card

      expect(page).to have_css(".supports.-counter .dt-support-price", text: investment.formatted_price)
      expect(page).to have_css("form.dt-support-form[action*='card=true'] button.dt-support-button.js-support-button",
                               text: words(:offer))
      expect(page).to have_css(".dt-support-button .dt-support-button--count", text: "0")
      expect(page).not_to have_css(".dt-support-button i")
      expect(page).not_to have_css(".button-support")
    end

    it "tells the status of the ballot what a vote is worth" do
      render_card

      expect(page).to have_css(".supports.-counter .js-ballot-worth[hidden][data-id='#{investment.id}']" \
                               "[data-worth='12000']", visible: :all)
    end

    it "counts a vote as one where voters have a number of votes" do
      budget.update_columns(voting_style: "approval")

      render_card

      expect(page).to have_css(".js-ballot-worth[data-worth='1']", visible: :all)
    end

    it "counts the votes of the line where voters hand out their votes" do
      budget.update_columns(voting_style: "distributed")
      Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: investment.heading,
                               group: investment.group, budget: budget, line_weight: 3).save!(validate: false)

      render_card(ballot: ballot.reload)

      expect(page).to have_css(".js-ballot-worth[data-worth='3']", visible: :all)
    end

    it "shows a given vote and takes it back by deleting the line" do
      Budget::Ballot::Line.new(ballot: ballot, investment: investment, heading: investment.heading,
                               group: investment.group, budget: budget).save!(validate: false)

      render_card(ballot: ballot.reload)

      expect(page).to have_css(".supports.-counter.-voted .dt-support-button.-voted", text: words(:supported))
      expect(page).to have_css("form.dt-support-form input[name='_method'][value='delete']", visible: :all)
    end

    it "keeps the button in sight but out of reach when the budget is spent, and says why" do
      allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
        .and_return(:not_enough_money)

      render_card

      expect(page).to have_css("button.dt-support-button.-off[disabled]", text: words(:offer))
      expect(page).not_to have_css("form.dt-support-form")
      sentence = I18n.t("custom.budgets.ballot_status.reason.money",
                        amount: budget.formatted_amount(ballot.amount_available(investment.heading)))
      expect(page).to have_css(".supports.-counter p.dt-support-reason[title='#{sentence}'] " \
                               ".dt-support-reason--full", exact_text: sentence)
      # A row of the list says it in two or three words, the sentence stays for the ear.
      expect(page).to have_css("p.dt-support-reason .dt-support-reason--short[aria-hidden='true']",
                               exact_text: I18n.t("custom.budgets.ballot_status.reason_short.money"))
      expect(page).not_to have_css(".participation-not-allowed")
    end

    it "says that the budget is spent where nothing at all is left" do
      investment.heading.update_columns(price: 0)
      allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
        .and_return(:not_enough_money)

      render_card

      expect(page).to have_css("button.dt-support-button.-off[disabled]")
      expect(page).to have_css("p.dt-support-reason .dt-support-reason--full",
                               exact_text: I18n.t("custom.budgets.ballot_status.reason.money_complete"))
      expect(page).to have_css("p.dt-support-reason .dt-support-reason--short", exact_text: I18n.t(
        "custom.budgets.ballot_status.reason_short.money_complete"
      ))
    end

    it "says that all votes are given where voters have a number of votes" do
      budget.update_columns(voting_style: "approval")
      allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
        .and_return(:not_enough_available_votes)

      render_card

      expect(page).to have_css("button.dt-support-button.-off[disabled]", text: words(:offer))
      expect(page).to have_css("p.dt-support-reason .dt-support-reason--full",
                               exact_text: I18n.t("custom.budgets.ballot_status.reason.votes"))
      expect(page).to have_css("p.dt-support-reason .dt-support-reason--short",
                               exact_text: I18n.t("custom.budgets.ballot_status.reason_short.votes"))
      expect(page).not_to have_css(".participation-not-allowed")
    end

    it "keeps the note of the phase for every other reason" do
      allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
        .and_return(:organization)

      render_card

      expect(page).not_to have_css(".dt-support-reason")
    end

    it "leaves the count out where the phase keeps it to itself" do
      allow_any_instance_of(ProjektPhase).to receive(:feature?) do |_phase, key|
        key == "resource.hide_ballots_count"
      end

      render_card

      expect(page).to have_css(".dt-support-button", text: words(:offer))
      expect(page).not_to have_css(".dt-support-button--count")
      expect(page).not_to have_css(".dt-support-total")
    end

    it "leads visitors to the sign-in" do
      sign_in(nil)
      allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
        .and_return(:not_logged_in)

      render_card(ballot: nil)

      expect(page).to have_css("a.dt-support-button[href='/users/sign_in']", text: words(:offer))
      expect(page).not_to have_css("form.dt-support-form")
    end

    it "asks for the points above the button where voters hand out points" do
      budget.update_columns(voting_style: "distributed")
      allow_any_instance_of(Budget::Ballot).to receive(:amount_available).and_return(3)

      render_card

      form_id = "ballot_form_budget_investment_#{investment.id}"
      expect(page).to have_css("form##{form_id}.dt-support-form")
      expect(page).to have_css(".dt-support-weight select[name='line_weight'][form='#{form_id}'] option", count: 3)
    end
  end
end
