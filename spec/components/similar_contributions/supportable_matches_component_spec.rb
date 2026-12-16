require "rails_helper"

describe SimilarContributions::SupportableMatchesComponent, type: :component do
  let(:projekt_phase) { create(:proposal_phase) }
  let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }
  let(:matches) do
    [SimilarContributions::Ranking::Match.new(resource: proposal, relevance: 90, reason: "The same wish")]
  end

  def feature(key)
    projekt_phase.settings.find_or_initialize_by(key: "feature.#{key}").update!(value: "active")
  end

  def render_matches(surface)
    render_inline(described_class.new(matches, variant: surface.to_sym, surface: surface))
  end

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
    feature("resource.allow_voting")
  end

  it "offers the support with the button of the redesign, held under the name of its surface" do
    render_matches("notice")

    holder = "#notice_proposal_#{proposal.id}_votes.similar-contributions-match--support"

    expect(page).to have_css("#{holder} .supports.-counter button.dt-support-button.js-support-button", count: 1)
    expect(page).to have_css("#{holder} input[type='hidden'][name='counter'][value='true']", visible: :all)
    expect(page).not_to have_css("#{holder} input[name='show_share_popup']", visible: :all)
    expect(page).not_to have_css(".dt-support-share")
    expect(page).not_to have_css(".supports.text-center")
    expect(page).not_to have_css(".button-support")
  end

  it "offers a vote in favour and against as the rating" do
    feature("resource.enable_up_and_down_voting")

    render_matches("decision")

    holder = "#decision_proposal_#{proposal.id}_votes.similar-contributions-match--support"

    expect(page).to have_css("#{holder} .supports.-counter.-rating button.dt-rate-button.js-support-button",
                             count: 2)
    expect(page).to have_css("#{holder} input[type='hidden'][name='counter'][value='true']",
                             visible: :all, count: 2)
    expect(page).not_to have_css(".supports.text-center")
    expect(page).not_to have_css(".in-favor-against")
  end
end
