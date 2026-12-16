require "rails_helper"

describe Budgets::Investments::VotesComponent, type: :component, controller: ApplicationController do
  let(:investment) { create(:budget_investment, feasibility: "feasible") }
  let(:budget) { investment.budget }
  let(:user) { create(:user) }

  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  def render_votes(card: true)
    render_inline(described_class.new(investment, investment_ids: [investment.id], card: card))
  end

  before do
    allow_any_instance_of(Budget).to receive(:selecting?).and_return(true)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_selectable_by).and_return(nil)
    sign_in(user)
  end

  it "offers the support as the one button of the cards, with the count" do
    render_votes

    expect(page).to have_css(".supports.-counter form.dt-support-form button.dt-support-button.js-support-button")
    expect(page).to have_css(".dt-support-button .dt-support-button--count", text: "0")
    expect(page).to have_css("input[name='card'][value='true']", visible: :all)
    expect(page).not_to have_css(".button-support")
  end

  it "withdraws a support by deleting the vote" do
    investment.vote_by(voter: user, vote: "yes")

    render_votes

    expect(page).to have_css(".supports.-counter.-voted .dt-support-button.-voted")
    expect(page).to have_css("form.dt-support-form input[name='_method'][value='delete']", visible: :all)
    expect(page).to have_css(".dt-support-button--count", text: "1")
  end

  it "leads visitors to the sign-in" do
    sign_in(nil)

    render_votes

    expect(page).to have_css("a.dt-support-button[href='/users/sign_in']")
    expect(page).not_to have_css("form.dt-support-form")
  end

  it "asks for the points above the button where supporters hand out points" do
    budget.update_columns(voting_style: "distributed")

    render_votes

    form_id = "support_form_budget_investment_#{investment.id}"
    expect(page).to have_css("form##{form_id}.dt-support-form")
    expect(page).to have_css(".dt-support-weight select[name='vote_weight'][form='#{form_id}'] option", count: 3)
    expect(page).to have_css(".dt-support-weight label[for='vote_weight_budget_investment_#{investment.id}']")
  end

  it "keeps its own look on the page of an investment" do
    render_votes(card: false)

    expect(page).to have_css(".supports .in-favor .button-support")
    expect(page).not_to have_css(".supports.-counter")
  end
end
