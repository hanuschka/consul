require "rails_helper"

# The AI flow of an entry: the citizen writes an idea, the AI writes a draft, the citizen
# checks it in the form of "create an entry", the phase evaluates it, the entry is handed in.
# Every step opens with the same head. A draft only moves on from the form once it passed
# what the form asks of a new entry, and a phase with criteria only takes a draft whose
# evaluation went through.
describe "The AI flow of an entry", type: :request do
  let(:author) { create(:user, :verified, username: "Anna Example") }
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
    end
  end

  let(:completed) do
    { "stage" => "completed",
      "soft" => { "total_score" => 39, "overall_feedback" => "Clear and useful.",
                  "criteria" => [{ "name" => "Use for many", "score" => 23, "feedback" => "Many families." },
                                 { "name" => "Feasible", "score" => 16, "feedback" => "Costs are open." }] } }
  end
  let(:hard_failed) do
    { "stage" => "hard_failed",
      "failed_criterion" => { "name" => "About the park", "description" => "The entry is about the park.",
                              "feedback" => "The traffic light is outside the park." } }
  end

  before { login_as(author) }

  def text(key, **options)
    I18n.t("custom.ai_flow.#{key}", **options)
  end

  def with_criteria
    projekt_phase.user_resource_criteria.create!(kind: "hard", name: "About the park",
                                                 description: "The entry is about the park.",
                                                 ai_instruction: "Is it about the park?")
    projekt_phase.user_resource_criteria.create!(kind: "soft", name: "Use for many",
                                                 description: "How many people gain from it?",
                                                 ai_instruction: "How many gain?")
  end

  def draft(result: nil)
    Proposal.new(draft: true, projekt_phase: projekt_phase, author: author,
                 ai_idea_text: "A fountain at the playground").tap do |proposal|
      proposal.translations.build(locale: I18n.default_locale, title: "A drinking fountain",
                                  description: "<p>There is no water at the playground.</p>")
      proposal.ai_evaluation_result = result
      proposal.save!(validate: false)
    end
  end

  def form_params(proposal, title: "A fountain for everybody", **attributes)
    translation = proposal.translations.first

    { proposal: { resource_terms: "1",
                  translations_attributes: { "0" => { id: translation.id, locale: translation.locale,
                                                      title: title,
                                                      description: translation.description } } }
      .merge(attributes) }
  end

  # The evaluation is the call to the AI: here it only stores what it would have found.
  def evaluation_finds(result)
    allow(ProposalAiDraft::EvaluateTwoTierService).to receive(:call) do |resource:|
      resource.update_columns(ai_evaluation_result: result)
    end
  end

  def stored(proposal)
    Proposal.unscoped.find(proposal.id)
  end

  def main(path)
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("main.dt-ai-flow")
  end

  describe "the step of the idea" do
    it "opens with the head of the flow: the way back, the steps and the step as the heading" do
      with_criteria

      page = main(generate_proposal_new_path(projekt_phase_id: projekt_phase.id))

      expect(page).to have_css(".dt-dashboard-head.-plain a.back")
      expect(page).to have_css("nav.dt-ai-steps ol li", count: 4)
      expect(page).to have_css("li.dt-ai-step.-current[aria-current='step']", text: text("steps.idea"))
      expect(page).to have_css("h1", exact_text: text("idea.title"), count: 1)
    end

    it "shows the field first and the criteria of the phase beside it, folded on a phone" do
      with_criteria

      page = main(generate_proposal_new_path(projekt_phase_id: projekt_phase.id))

      expect(page).to have_css("form.js-ai-flow-step1-form textarea#idea_text[maxlength='600'][required]")
      expect(page).to have_css("label[for='idea_text']", text: text("idea.label"))
      expect(page).to have_css("aside.sidebar h2", text: text("criteria.title"))
      expect(page).to have_css("aside.sidebar .dt-ai-criteria li", text: "About the park")
      expect(page).to have_css("details.dt-ai-fold summary", text: text("criteria.show", count: 2))
    end

    it "has three steps and no side column in a phase without criteria" do
      page = main(generate_proposal_new_path(projekt_phase_id: projekt_phase.id))

      expect(page).to have_css("nav.dt-ai-steps ol li", count: 3)
      expect(page).to have_no_css("li.dt-ai-step", text: text("steps.evaluation"))
      expect(page).to have_no_css("aside.sidebar")
      expect(page).to have_no_css("details.dt-ai-fold")
    end

    it "keeps the idea in the field on the way back from the draft" do
      page = main(generate_proposal_new_path(projekt_phase_id: projekt_phase.id, idea_text: "A fountain"))

      expect(page).to have_field("idea_text", with: "A fountain")
    end
  end

  describe "the step of the draft" do
    it "is the form of a new entry under the head of the flow, with preview and checklist" do
      with_criteria

      page = main(generate_proposal_edit_draft_path(draft))

      expect(page[:class]).to include("user-resources-form", "-sheet")
      expect(page["data-sheet-validate"]).to eq "true"
      expect(page).to have_css("li.dt-ai-step.-current", text: text("steps.draft"))
      expect(page).to have_css("h1", exact_text: text("draft.title"), count: 1)
      expect(page).to have_css(".dt-notice.dt-ai-lead", text: text("draft.lead_title"))
      expect(page).to have_css(".dt-ai-lead details", text: "A fountain at the playground")
      expect(page).to have_field(with: "A drinking fountain")
      expect(page).to have_css("aside.dt-sheet-side .dt-checklist")
      expect(page).to have_css("input[type='checkbox'][name='proposal[resource_terms]']")
      expect(page).to have_css("button.js-user-resource-submit", text: text("draft.next"))
      expect(page).to have_link(text("draft.back"))
    end

    it "hands the entry in from here in a phase without criteria" do
      page = main(generate_proposal_edit_draft_path(draft))

      expect(page).to have_css("button.js-user-resource-submit", text: text("draft.submit"))
    end

    it "saves what the citizen changed and goes on to the evaluation" do
      with_criteria
      evaluation_finds(completed)
      proposal = draft

      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal)

      expect(response).to redirect_to(generate_proposal_evaluation_path(stored(proposal)))
      expect(stored(proposal).title).to eq "A fountain for everybody"
      expect(stored(proposal)).to be_draft
    end

    it "does not go on without the consent and leaves the draft as it was" do
      with_criteria
      evaluation_finds(completed)
      proposal = draft

      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal, resource_terms: "0")

      expect(response).to have_http_status(:ok)
      expect(Capybara.string(response.body)).to have_css("main.dt-ai-flow.user-resources-form")
      expect(ProposalAiDraft::EvaluateTwoTierService).not_to have_received(:call)
      expect(stored(proposal).title).to eq "A drinking fountain"
    end

    it "asks for the sentiment where the phase asks for one" do
      with_criteria
      evaluation_finds(completed)
      projekt_phase.settings.find_or_initialize_by(key: "feature.form.sentiments").update!(value: "active")
      sentiment = Sentiment.create!(projekt_phase: projekt_phase, name: "Idea", color: "#2e7d32")
      proposal = draft

      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal)

      expect(response).to have_http_status(:ok)
      expect(ProposalAiDraft::EvaluateTwoTierService).not_to have_received(:call)

      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal, sentiment_id: sentiment.id)

      expect(response).to redirect_to(generate_proposal_evaluation_path(stored(proposal)))
    end

    it "drops the evaluation of the earlier text with every change" do
      with_criteria
      allow(ProposalAiDraft::EvaluateTwoTierService).to receive(:call)
      proposal = draft(result: completed)

      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal)

      expect(stored(proposal).ai_evaluation_result).to be_blank
    end

    it "publishes the entry in a phase without criteria" do
      proposal = draft

      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal)

      expect(response).to redirect_to(generate_proposal_success_path(stored(proposal)))
      expect(stored(proposal)).not_to be_draft
    end
  end

  describe "the step of the evaluation" do
    it "shows the points of every criterion and lets a draft that passed be handed in" do
      with_criteria
      proposal = draft(result: completed)

      page = main(generate_proposal_evaluation_path(proposal))

      expect(page).to have_css("li.dt-ai-step.-current", text: text("steps.evaluation"))
      expect(page).to have_css(".dt-ai-evaluation--total", text: "39")
      expect(page).to have_css(".dt-ai-evaluation--total", text: text("evaluation.total_of", max: 50))
      expect(page).to have_css(".dt-ai-evaluation--criteria li", count: 2)
      expect(page).to have_css(".dt-ai-evaluation--criteria li h2", text: "Feasible")
      expect(page).to have_css(".dt-ai-evaluation--track.-low", count: 1)
      expect(page).to have_css(".dt-notice.-success h2", text: text("evaluation.passed_title"))
      expect(page).to have_css("form[action='#{generate_proposal_publish_path(proposal)}']")
      expect(page).to have_button(text("evaluation.submit"))
      expect(page).to have_link(text("evaluation.revise"), href: generate_proposal_edit_draft_path(proposal))
    end

    it "only lets a draft be revised that misses a mandatory criterion" do
      with_criteria
      proposal = draft(result: hard_failed)

      page = main(generate_proposal_evaluation_path(proposal))

      expect(page).to have_css(".dt-notice.-warning h2", text: text("evaluation.hard_failed_title"))
      expect(page).to have_css(".dt-ai-evaluation--failed h3", text: "About the park")
      expect(page).to have_css(".dt-ai-evaluation--feedback", text: "The traffic light is outside the park.")
      expect(page).to have_link(text("evaluation.revise"))
      expect(page).to have_no_button(text("evaluation.submit"))
      expect(page).to have_no_button(text("evaluation.retry"))
      expect(page).to have_no_css("form[action='#{generate_proposal_publish_path(proposal)}']")
    end

    it "offers to evaluate again where the evaluation did not run through" do
      with_criteria
      proposal = draft(result: { "stage" => "error" })

      page = main(generate_proposal_evaluation_path(proposal))

      expect(page).to have_css(".dt-notice.-warning h2", text: text("evaluation.error_title"))
      expect(page).to have_css("form.js-ai-flow-wait-form[action='#{generate_proposal_publish_checked_path(proposal)}']")
      expect(page).to have_button(text("evaluation.retry"))
      expect(page).to have_no_button(text("evaluation.submit"))
    end
  end

  describe "handing the entry in" do
    def send_form(proposal)
      patch generate_proposal_update_draft_path(proposal), params: form_params(proposal)
    end

    it "publishes a draft that went through the form and passed the evaluation" do
      with_criteria
      evaluation_finds(completed)
      proposal = draft
      send_form(proposal)

      patch generate_proposal_publish_path(proposal)

      expect(response).to redirect_to(generate_proposal_success_path(stored(proposal)))
      expect(stored(proposal)).not_to be_draft
    end

    it "sends a draft handed in through the similarity check's publish back to its form" do
      proposal = draft

      patch publish_draft_proposal_path(proposal), as: :json

      expect(response.parsed_body["redirect_url"]).to eq(generate_proposal_edit_draft_path(proposal))
      expect(stored(proposal)).to be_draft
    end

    it "refuses a draft that misses a mandatory criterion" do
      with_criteria
      evaluation_finds(hard_failed)
      proposal = draft
      send_form(proposal)

      patch generate_proposal_publish_path(proposal)

      expect(response).to redirect_to(generate_proposal_evaluation_path(stored(proposal)))
      expect(stored(proposal)).to be_draft
    end

    it "refuses a draft whose evaluation did not run through" do
      with_criteria
      evaluation_finds({ "stage" => "error" })
      proposal = draft
      send_form(proposal)

      patch generate_proposal_publish_path(proposal)

      expect(response).to redirect_to(generate_proposal_evaluation_path(stored(proposal)))
      expect(stored(proposal)).to be_draft
    end

    it "refuses a draft that never went through the form, whatever is stored with it" do
      with_criteria
      proposal = draft(result: completed)

      patch generate_proposal_publish_path(proposal)

      expect(response).to redirect_to(generate_proposal_edit_draft_path(proposal))
      expect(stored(proposal)).to be_draft
    end

    it "does not evaluate or publish past the form on the way of the similarity check" do
      allow(ProposalAiDraft::EvaluateTwoTierService).to receive(:call)
      proposal = draft

      patch generate_proposal_publish_checked_path(proposal), as: :json

      expect(response.parsed_body).to eq("status" => "failed",
                                         "redirect_url" => generate_proposal_edit_draft_path(proposal))
      expect(ProposalAiDraft::EvaluateTwoTierService).not_to have_received(:call)
      expect(stored(proposal)).to be_draft
    end

    it "is closed to everybody but the author" do
      proposal = draft(result: completed)
      login_as(create(:user, :verified))

      patch generate_proposal_publish_path(proposal)

      expect(stored(proposal)).to be_draft
    end
  end

  describe "with the check for similar entries" do
    before do
      allow(SimilarContributions::Scopes).to receive(:enabled_for?).and_return(true)
      allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    end

    it "starts the check from the form and goes on to the evaluation from its window" do
      with_criteria
      evaluation_finds(completed)
      proposal = draft

      expect do
        patch generate_proposal_update_draft_path(proposal), params: form_params(proposal), as: :json
      end.to have_enqueued_job(SimilarContributions::CheckJob)

      expect(response.parsed_body).to include(
        "status" => "processing",
        "publish_url" => generate_proposal_publish_checked_path(stored(proposal))
      )
      expect(ProposalAiDraft::EvaluateTwoTierService).not_to have_received(:call)

      patch generate_proposal_publish_checked_path(proposal), as: :json

      expect(response.parsed_body).to eq(
        "status" => "advanced",
        "redirect_url" => generate_proposal_evaluation_path(stored(proposal))
      )
      expect(ProposalAiDraft::EvaluateTwoTierService).to have_received(:call).once
    end

    it "answers the form with the messages of its fields where something is missing" do
      proposal = draft

      expect do
        patch generate_proposal_update_draft_path(proposal),
              params: form_params(proposal, resource_terms: "0"), as: :json
      end.not_to have_enqueued_job(SimilarContributions::CheckJob)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body["status"]).to eq "invalid"
      expect(response.parsed_body["field_errors"]).to be_present
    end
  end

  describe "the step after handing in" do
    let(:proposal) do
      create(:proposal, title: "Shade at the playground", author: author, projekt_phase: projekt_phase,
                        published_at: 1.minute.ago)
    end

    it "names the entry in a row that leads to it and offers the two ways on" do
      page = main(generate_proposal_success_path(proposal))

      expect(page).to have_css("li.dt-ai-step.-current", text: text("steps.submitted"))
      expect(page).to have_css("li.dt-ai-step.-done", count: 2)
      expect(page).to have_css("h1", exact_text: text("submitted.title"), count: 1)
      expect(page).to have_css("a.dt-dashboard-entry[href='#{proposal_path(proposal)}']",
                               text: "Shade at the playground")
      expect(page).to have_link(text("submitted.again"),
                                href: generate_proposal_new_path(projekt_phase_id: projekt_phase.id))
      expect(page).to have_link(text("submitted.back"))
      expect(page).to have_no_content(text("submitted.review"))
    end

    it "says that the entry is reviewed first where the phase does so" do
      proposal.update_columns(admin_accepted: false)

      page = main(generate_proposal_success_path(proposal))

      expect(page).to have_content(text("submitted.review"))
    end
  end

  describe "budget proposals" do
    let(:budget) { create(:budget, :with_heading, :accepting_now) }
    let(:projekt_phase) { budget.projekt_phase }
    let(:investment) do
      Budget::Investment.new(draft: true, budget: budget, heading: budget.heading, author: author,
                             ai_idea_text: "A bench").tap do |record|
        record.translations.build(locale: I18n.default_locale, title: "A bench at the lake",
                                  description: "<p>There is none.</p>")
        record.save!(validate: false)
      end
    end

    before do
      Setting["process.budgets"] = true
      projekt_phase.projekt.update!(activated: true)
      ProjektPhaseSetting.create!(projekt_phase: projekt_phase,
                                  key: "feature.resource.users_can_create_investment_proposals",
                                  value: "active")
    end

    it "go through the same steps" do
      main(generate_budget_investment_new_path(projekt_phase_id: projekt_phase.id))

      page = main(generate_budget_investment_edit_draft_path(investment))

      expect(page).to have_css("h1", exact_text: text("draft.title"), count: 1)
      expect(page).to have_field(with: "A bench at the lake")
      expect(page).to have_css("button.js-user-resource-submit", text: text("draft.submit"))

      page = main(generate_budget_investment_success_path(investment))

      expect(page).to have_css("a.dt-dashboard-entry[href='#{budget_investment_path(budget, investment)}']")
    end
  end

  describe "in the old look" do
    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    it "keeps its pages and the short form of the draft" do
      get generate_proposal_new_path(projekt_phase_id: projekt_phase.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("ai-proposal-flow--page")
      expect(response.body).not_to include("dt-ai-flow")

      get generate_proposal_edit_draft_path(draft)

      page = Capybara.string(response.body)

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("main.ai-proposal-flow--page .user-resources-form.-embbeded-in-ai-flow")
      expect(page).to have_css(".user-resources-form[data-sheet-validate='false']")
      expect(page).to have_css("input[type='checkbox'][name='proposal[resource_terms]']")
      expect(page).to have_no_css("aside.dt-sheet-side")
    end

    it "does not offer to hand in a draft that misses a mandatory criterion either" do
      with_criteria
      proposal = draft(result: hard_failed)

      get generate_proposal_evaluation_path(proposal)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include(generate_proposal_publish_path(proposal))
    end
  end
end
