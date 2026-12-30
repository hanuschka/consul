require "rails_helper"

describe AiProposalFlow::HeadComponent do
  let(:projekt_phase) { create(:proposal_phase) }

  def with_criteria
    projekt_phase.user_resource_criteria.create!(kind: "soft", name: "Use for many", ai_instruction: "How many gain?")
  end

  def steps_text(key, **options)
    I18n.t("custom.ai_flow.steps.#{key}", **options)
  end

  it "marks the steps before the current one as done, in words as well" do
    with_criteria

    render_inline AiProposalFlow::HeadComponent.new(projekt_phase: projekt_phase, step: :evaluation)

    expect(page).to have_css("nav.dt-ai-steps[aria-label='#{steps_text("label")}'] ol li", count: 4)
    expect(page).to have_css("li.dt-ai-step.-done", count: 2)
    expect(page).to have_css("li.dt-ai-step.-done .show-for-sr", text: steps_text("done"), count: 2)
    expect(page).to have_css("li.dt-ai-step.-current[aria-current='step']", text: steps_text("evaluation"), count: 1)
    expect(page).to have_css("li.dt-ai-step.-open", text: steps_text("submitted"), count: 1)
    expect(page).to have_css("h1", exact_text: I18n.t("custom.ai_flow.evaluation.title"))
  end

  it "says the step in one line for a phone, hidden from a screen reader that has the list" do
    with_criteria

    render_inline AiProposalFlow::HeadComponent.new(projekt_phase: projekt_phase, step: :draft)

    expect(page).to have_css("p.dt-ai-steps--short[aria-hidden='true']",
                             exact_text: steps_text("short", number: 2, total: 4, name: steps_text("draft")))
  end

  it "counts three steps in a phase without criteria" do
    render_inline AiProposalFlow::HeadComponent.new(projekt_phase: projekt_phase, step: :submitted)

    expect(page).to have_css("ol li", count: 3)
    expect(page).to have_css("p.dt-ai-steps--short",
                             exact_text: steps_text("short", number: 3, total: 3, name: steps_text("submitted")))
  end

  it "leads back to the phase on the page of the project and shows what the step is for" do
    render_inline(AiProposalFlow::HeadComponent.new(projekt_phase: projekt_phase, step: :idea)) { "What it is for" }

    expect(page).to have_css("a.back[href*='projekt_phase_id=#{projekt_phase.id}']", text: projekt_phase.projekt.title)
    expect(page).to have_css(".dt-dashboard-head--intro", text: "What it is for")
  end
end
