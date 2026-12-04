require "rails_helper"

describe Pages::Projekts::PhaseHeadComponent, type: :component do
  let(:phase) { create(:proposal_phase, start_date: 2.days.ago, end_date: 10.days.from_now) }

  before { allow(vc_test_controller).to receive(:current_user).and_return(nil) }

  it "gives name and time of the phase and no further line of its own" do
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head h2.phase-head--title", text: phase.title)
    expect(page).to have_css(".phase-head--meta .time-icon")
    expect(page).to have_no_css(".phase-head--details")
    expect(page).to have_no_css(".phase-head--action")
  end

  it "shows below the time what the phase adds to its head" do
    render_inline(described_class.new(phase)) do |head|
      head.with_details { "Step 2 of 3: Voting" }
    end

    expect(page).to have_css(".phase-head--text .phase-head--meta + .phase-head--details",
                             text: "Step 2 of 3: Voting")
  end
end
