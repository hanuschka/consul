require "rails_helper"

describe Pages::Projekts::PhaseHeadComponent, type: :component do
  let(:phase) { create(:proposal_phase, start_date: 2.days.ago, end_date: 10.days.from_now) }

  before { allow(vc_test_controller).to receive(:current_user).and_return(nil) }

  it "gives who may take part and a time line from start to end with the days left" do
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head--meta")
    expect(page).to have_no_css(".phase-head--meta .time-icon")
    expect(page).to have_css(".phase-head--timeline[aria-hidden='true'] .phase-head--line[style*='--phase-progress: 17%']")
    expect(page).to have_css(".phase-head--left", text: I18n.l(phase.start_date.to_date, format: :date_only))
    expect(page).to have_no_css(".phase-head--details")
    expect(page).to have_no_css(".phase-head--action")
    expect(page).to have_no_css(".phase-head--subnav")
  end

  it "names the phase for screen readers only, its tab in the phase bar shows the name" do
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head > h2.phase-head--title.show-for-sr", text: phase.title)
    expect(page).to have_no_css(".phase-head--row h2")
  end

  it "keeps the sections of the phase before the line with marks, time line and button" do
    render_inline(described_class.new(phase)) do |head|
      head.with_action { "Button" }
      head.with_subnav { "<nav class='sections'>Overview</nav>".html_safe }
    end

    expect(page).to have_css(".phase-head > .phase-head--subnav + .phase-head--row")
    expect(page).to have_css(".phase-head--subnav nav.sections", text: "Overview")
    expect(page).to have_css(".phase-head--row > .phase-head--text + .phase-head--when + .phase-head--action")
  end

  it "puts the dot at the start before the phase begins and at the end after it is over" do
    phase.update!(start_date: 3.days.from_now, end_date: 10.days.from_now)
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head--line[style*='--phase-progress: 0%']")

    phase.update!(start_date: 10.days.ago, end_date: 3.days.ago)
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head--line[style*='--phase-progress: 100%']")
  end

  it "names the end of a finished phase once, at the end of the line, and beside it only that it is over" do
    phase.update!(start_date: 20.days.ago, end_date: 3.days.ago)
    end_label = I18n.l(phase.end_date.to_date, format: :date_only)
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head--timeline .phase-head--date:last-child", exact_text: end_label)
    expect(page).to have_css(".phase-head--left .phase-head--status",
                             exact_text: I18n.t("custom.projekt_phases.head.finished"))
    expect(page).to have_no_text(I18n.l(phase.end_date.to_date, format: :long))
    expect(page).to have_css(".phase-head--left .show-for-sr",
                             text: I18n.t("custom.projekt_phases.head.range",
                                          start: I18n.l(phase.start_date.to_date, format: :date_only),
                                          end: end_label))
  end

  it "keeps the days left beside the line of a running phase" do
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head--left .phase-head--status",
                             exact_text: I18n.t("custom.shared.dates.days_left", count: 10))
  end

  it "tells the time beside who may take part when the phase has no end" do
    phase.update!(end_date: nil)
    render_inline(described_class.new(phase))

    expect(page).to have_css(".phase-head--meta .time-icon")
    expect(page).to have_no_css(".phase-head--timeline")
  end

  it "shows below the marks what the phase adds to its head" do
    render_inline(described_class.new(phase)) do |head|
      head.with_details { "Step 2 of 3: Voting" }
    end

    expect(page).to have_css(".phase-head--text .phase-head--meta + .phase-head--details",
                             text: "Step 2 of 3: Voting")
  end
end
