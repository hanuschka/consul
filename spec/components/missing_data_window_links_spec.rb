require "rails_helper"

# The notes of the modules tell the link "enter missing data" their phase, so it opens the form
# in the window on the same page instead of leading to the verification (CON-3642). What the
# link itself decides is pinned in spec/helpers/links_helper_spec.rb.
describe "Link to the missing account data in the notes of the modules", type: :component,
                                                                         controller: ApplicationController do
  let(:user) { create(:user) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(user)
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(:missing_user_data)
    allow_any_instance_of(ProjektPhase).to receive(:missing_user_data_fields).and_return([:plz])
  end

  def have_window_link_for(phase)
    have_css("a.js-auth-window[href='/account/missing_data?projekt_phase_id=#{phase.id}']", visible: :all)
  end

  it "names the phase at the support button of a proposal" do
    proposal = create(:proposal)
    allow_any_instance_of(Proposals::NewVotesComponent).to receive(:projekt_phase_feature?).and_return(true)

    render_inline(Proposals::NewVotesComponent.new(proposal))

    expect(page).to have_window_link_for(proposal.projekt_phase)
  end

  it "names the phase at the button for a new entry" do
    phase = create(:proposal_phase)

    render_inline(Shared::NewButtonComponent.new(projekt_phase: phase))

    expect(page).to have_window_link_for(phase)
  end

  it "names the phase at the support button of a budget investment" do
    investment = create(:budget_investment, feasibility: "feasible")
    allow_any_instance_of(Budget).to receive(:selecting?).and_return(true)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_selectable_by)
      .and_return(:missing_user_data)

    render_inline(Budgets::Investments::VotesComponent.new(investment, investment_ids: [investment.id]))

    expect(page).to have_window_link_for(investment.budget.projekt_phase)
  end

  it "names the phase at the vote of a budget investment" do
    investment = create(:budget_investment, feasibility: "feasible", selected: true)
    ballot = Budget::Ballot.create!(user: user, budget: investment.budget)
    allow_any_instance_of(Budget).to receive(:balloting?).and_return(true)
    allow_any_instance_of(Budget::Investment).to receive(:reason_for_not_being_ballotable_by)
      .and_return(:missing_user_data)

    render_inline(Budgets::Investments::BallotComponent.new(
      investment: investment, investment_ids: [investment.id], ballot: ballot,
      top_level_active_projekts: nil, top_level_archived_projekts: nil
    ))

    expect(page).to have_window_link_for(investment.budget.projekt_phase)
  end

  it "names the phase at the door of a form" do
    phase = create(:formular_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)

    render_inline(FormularAnswers::GateComponent.new(phase, :missing_user_data))

    expect(page).to have_window_link_for(phase)
  end

  it "names the phase at the comment form" do
    proposal = create(:proposal)
    allow_any_instance_of(Shared::CommentsFormComponent).to receive(:render?).and_return(true)

    render_inline(Shared::CommentsFormComponent.new(proposal))

    expect(page).to have_window_link_for(proposal.projekt_phase)
  end
end
