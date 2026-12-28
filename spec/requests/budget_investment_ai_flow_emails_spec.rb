require "rails_helper"

# The AI flow drafts a budget proposal for the citizen; publishing it confirms it to the author.
describe "Email to the author of a budget proposal written in the AI flow", type: :request do
  include ActiveJob::TestHelper

  let(:author) { create(:user) }
  let(:budget) do
    create(:budget, :with_heading, :accepting_now).tap do |record|
      ProjektPhaseSetting.create!(projekt_phase: record.projekt_phase,
                                  key: "feature.resource.users_can_create_investment_proposals",
                                  value: "active")
    end
  end
  let!(:investment) do
    create(:budget_investment, author: author, heading: budget.heading, draft: true, published_at: nil)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)
    login_as(author)
  end

  def confirm_draft
    patch generate_budget_investment_update_draft_path(investment),
          params: { budget_investment: { title: "A bench by the river",
                                         description: "There is nowhere to sit along the path.",
                                         resource_terms: "1" }}
  end

  def publish
    patch generate_budget_investment_publish_path(investment)
  end

  def unscoped_investment
    Budget::Investment.unscope(where: :draft).find(investment.id)
  end

  def add_hard_criterion
    UserResourceCriteria.create!(projekt_phase: budget.projekt_phase, kind: "hard",
                                 name: "Public ground", ai_instruction: "Is it on public ground?")
  end

  it "mails the author when the phase has no criteria and the draft is confirmed" do
    expect { confirm_draft }
      .to have_enqueued_mail(Mailer, :budget_investment_created).with(investment)

    expect(response).to redirect_to(generate_budget_investment_success_path(investment))
    expect(unscoped_investment).not_to be_draft
  end

  it "sends nothing when the draft is handed in through the similarity check's publish" do
    investment.update_columns(ai_idea_text: "A bench by the river")

    expect { patch publish_draft_budget_investment_path(budget, investment), as: :json }
      .not_to have_enqueued_mail(Mailer, :budget_investment_created)

    expect(response.parsed_body["redirect_url"])
      .to eq(generate_budget_investment_edit_draft_path(investment))
    expect(unscoped_investment).to be_draft
  end

  def evaluation_finds(result)
    allow(ProposalAiDraft::EvaluateTwoTierService).to receive(:call) do |resource:|
      resource.update_columns(ai_evaluation_result: result)
    end
  end

  context "when the phase has criteria" do
    before { add_hard_criterion }

    it "sends nothing while the citizen looks at the evaluation" do
      evaluation_finds({ "stage" => "completed" })

      expect { confirm_draft }.not_to have_enqueued_mail(Mailer, :budget_investment_created)

      expect(response).to redirect_to(generate_budget_investment_evaluation_path(investment))
      expect(unscoped_investment).to be_draft
    end

    it "mails the author when the citizen submits after the evaluation" do
      evaluation_finds({ "stage" => "completed" })
      confirm_draft

      expect { publish }.to have_enqueued_mail(Mailer, :budget_investment_created).with(investment)

      expect(unscoped_investment).not_to be_draft
    end

    it "sends nothing when the draft failed a hard criterion" do
      evaluation_finds({ "stage" => "hard_failed" })
      confirm_draft

      expect { publish }.not_to have_enqueued_mail(Mailer, :budget_investment_created)

      expect(response).to redirect_to(generate_budget_investment_evaluation_path(investment))
      expect(unscoped_investment).to be_draft
    end
  end

  it "sends nothing when the citizen submits a budget proposal that is already published" do
    investment.update_columns(draft: false, published_at: 1.hour.ago)

    expect { publish }.not_to have_enqueued_mail(Mailer, :budget_investment_created)

    expect(response)
      .to redirect_to(generate_budget_investment_new_path(projekt_phase_id: budget.projekt_phase.id))
  end
end
