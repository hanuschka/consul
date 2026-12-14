require "rails_helper"

describe Pages::Projekts::PhaseSummaryComponent, type: :component do
  let(:phase) do
    create(:proposal_phase, start_date: 2.days.ago, end_date: 10.days.from_now, user_status: "verified")
  end

  before { allow(vc_test_controller).to receive(:current_user).and_return(nil) }

  it "tells the time of the phase and who may take part" do
    render_inline(Pages::Projekts::PhaseSummaryComponent.new(phase))

    expect(page).to have_css("span.time-icon", count: 1)
    expect(page).to have_css("span.time-icon", text: /\S/)
    expect(page).to have_css("span", minimum: 2)
  end

  it "tells only the time where the restrictions are left out" do
    render_inline(Pages::Projekts::PhaseSummaryComponent.new(phase, restrictions: false))

    expect(page).to have_css("span", count: 1)
    expect(page).to have_css("span.time-icon")
  end

  it "says that a phase without dates runs without an end" do
    phase.update!(start_date: nil, end_date: nil)

    render_inline(Pages::Projekts::PhaseSummaryComponent.new(phase, restrictions: false))

    expect(page).to have_css("span.time-icon", text: I18n.t("custom.shared.dates.no_dates"))
  end
end
