require "rails_helper"

# The proposal form shares the publishing service with budget proposals,
# but it only ever publishes proposals.
describe "Budget proposal confirmation from the proposal form", type: :request do
  include ActiveJob::TestHelper

  let(:author) { create(:user) }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    InvisibleCaptcha.timestamp_enabled = false
    login_as(author)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def submit
    post proposals_path, params: { proposal: {
      projekt_phase_id: projekt_phase.id, resource_terms: "1",
      translations_attributes: { "0" => { locale: I18n.default_locale, title: "More benches in the park",
                                          description: "So that people can rest on the way." }}
    }}
  end

  it "does not send budget_investment_created when a citizen publishes a proposal" do
    expect { submit }.not_to have_enqueued_mail(Mailer, :budget_investment_created)

    expect(Proposal.find_by!(author: author)).to be_published
  end

  it "sends the proposal confirmation instead" do
    expect { submit }.to have_enqueued_mail(Mailer, :proposal_created)
  end

  it "does not send budget_investment_created when a proposal is published after the similarity check" do
    proposal = create(:proposal, author: author, projekt_phase: projekt_phase, draft: true, published_at: nil)

    expect { patch publish_draft_proposal_path(proposal, format: :json) }
      .not_to have_enqueued_mail(Mailer, :budget_investment_created)

    expect(proposal.reload).to be_published
  end
end
