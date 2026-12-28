require "rails_helper"

# Who may contribute is asked when the form opens. The same question has to stand behind every
# request that hands a contribution in, whichever way it takes: the form, the check for similar
# contributions, a saved draft or the AI flow.
describe "Who may hand in a contribution", type: :request do
  let(:adult) { create(:user, date_of_birth: 30.years.ago) }
  let(:minor) { create(:user, date_of_birth: 15.years.ago) }
  let(:adults_only) { create(:age_range, min_age: 18, max_age: 120) }
  let(:refused) { I18n.t("custom.projekt_phases.permission_problem.submission_refused") }

  let(:proposal_phase) { running(create(:proposal_phase, active: true)) }
  let(:debate_phase) { running(ProjektPhase::DebatePhase.create!(projekt: create(:projekt), active: true)) }
  let(:budget) { create(:budget, :with_heading, :accepting_now) }
  let(:budget_phase) do
    budget.projekt_phase.tap do |phase|
      phase.settings.find_or_create_by!(key: "feature.resource.users_can_create_investment_proposals")
           .update!(value: "active")
    end
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.budgets"] = true
    Setting["process.debates"] = true
    InvisibleCaptcha.timestamp_enabled = false
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def running(phase)
    phase.projekt.update!(activated: true)
    phase.update!(start_date: 1.day.ago, end_date: 1.day.from_now)
    phase
  end

  def texts
    { resource_terms: "1",
      translations_attributes: { "0" => { locale: I18n.default_locale, title: "A bench by the river",
                                          description: "There is nowhere to sit along the path." }}}
  end

  def project_page(phase)
    page_path(phase.projekt.page.slug, projekt_phase_id: phase.id, anchor: "filter-subnav")
  end

  def expect_refusal(phase)
    expect(response).to redirect_to(project_page(phase))
    expect(flash[:alert]).to eq refused
  end

  shared_examples "a contribution of the phase" do
    def stored
      model.unscoped.count
    end

    it "takes the contribution of somebody the phase admits, verified or not" do
      phase.update!(age_restriction: adults_only)
      login_as(adult)

      expect { submit }.to change { stored }.by(1)
      expect(flash[:alert]).to be_blank
    end

    it "refuses somebody outside the age group and stores nothing" do
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      expect { submit }.not_to change { stored }
      expect_refusal(phase)
    end

    it "refuses somebody from another area and takes the one who lives there" do
      here = create(:geozone)
      phase.update!(geozone_restricted: "only_geozones", geozone_restrictions: [here])
      adult.update_columns(plz: "12345", geozone_id: create(:geozone).id)
      login_as(adult)

      expect { submit }.not_to change { stored }
      expect_refusal(phase)

      adult.update_columns(geozone_id: here.id)
      login_as(User.find(adult.id))

      expect { submit }.to change { stored }.by(1)
    end

    it "refuses an unverified account where the phase asks for a verified one" do
      phase.update!(user_status: "verified")
      login_as(adult)

      expect { submit }.not_to change { stored }
      expect_refusal(phase)
    end

    it "refuses contributions while the phase is switched off" do
      phase.update!(active: false)
      login_as(adult)

      expect { submit }.not_to change { stored }
      expect(response).to have_http_status(:redirect)
    end

    it "still takes the contribution of staff, whatever the phase asks for" do
      phase.update!(age_restriction: adults_only)
      manager = create(:projekt_manager_assignment, :manage, projekt: phase.projekt).projekt_manager.user

      [create(:administrator).user, manager].each do |staff|
        login_as(staff)

        expect { submit }.to change { stored }.by(1)
      end
    end

    it "leads to the page of the project, which gives the reason at its button" do
      phase.update!(age_restriction: adults_only)
      login_as(minor)
      submit
      follow_redirect!

      expect(Capybara.string(response.body))
        .to have_css(".new-resource-not-allowed-message", visible: :all,
                                                          text: phase.age_restriction_formatted)
      expect(response.body).to include(refused)
    end
  end

  describe "a proposal" do
    let(:phase) { proposal_phase }
    let(:model) { Proposal }

    def submit(format: nil, **params)
      post proposals_path(format: format),
           params: { proposal: texts.merge(projekt_phase_id: phase.id) }.merge(params)
    end

    it_behaves_like "a contribution of the phase"

    it "refuses it after the end of the phase" do
      phase.update!(start_date: 1.month.ago, end_date: 1.day.ago)
      login_as(adult)

      expect { submit }.not_to change { Proposal.unscoped.count }
      expect_refusal(phase)
    end

    it "refuses citizens where only staff may contribute" do
      phase.settings.find_by!(key: "feature.resource.users_can_create_proposals").update!(value: "")
      login_as(adult)

      expect { submit }.not_to change { Proposal.unscoped.count }
      expect_refusal(phase)
    end

    it "refuses one more than the phase allows for each person" do
      allow_any_instance_of(ProjektPhase::ProposalPhase).to receive(:max_submissions_per_user).and_return(1)
      login_as(adult)

      expect { submit }.to change(Proposal, :count).by(1)
      expect { submit }.not_to change { Proposal.unscoped.count }
      expect_refusal(phase)
    end

    it "refuses a draft for later as well" do
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      expect { submit(save_draft: "1") }.not_to change { Proposal.unscoped.count }
      expect_refusal(phase)
    end

    it "sends the form that waits for an answer by script to the page of the project" do
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      expect { submit(format: :json) }.not_to change { Proposal.unscoped.count }
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq("status" => "failed", "redirect_url" => project_page(phase))
    end

    it "publishes no draft of somebody the phase excludes" do
      draft = create(:proposal, author: minor, projekt_phase: phase, draft: true, published_at: nil)
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      patch publish_draft_proposal_path(draft), as: :json
      expect(response.parsed_body["redirect_url"]).to eq project_page(phase)

      expect(Proposal.unscoped.find(draft.id)).to be_draft
    end

    it "publishes the draft of somebody the phase admits" do
      draft = create(:proposal, author: adult, projekt_phase: phase, draft: true, published_at: nil)
      phase.update!(age_restriction: adults_only)
      login_as(adult)

      patch publish_draft_proposal_path(draft), as: :json

      expect(response.parsed_body["status"]).to eq "published"
      expect(Proposal.unscoped.find(draft.id)).not_to be_draft
    end

    it "moves no proposal into a phase that excludes its author" do
      other = running(create(:proposal_phase, active: true))
      proposal = create(:proposal, author: minor, projekt_phase: other)
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      patch proposal_path(proposal), params: { proposal: { projekt_phase_id: phase.id }}

      expect_refusal(phase)
      expect(proposal.reload.projekt_phase).to eq other
    end

    it "lets the author change the text without leaving the phase" do
      proposal = create(:proposal, author: adult, projekt_phase: phase)
      login_as(adult)

      patch proposal_path(proposal),
            params: { proposal: { projekt_phase_id: phase.id, video_url: "https://vimeo.com/7232823" }}

      expect(response).to redirect_to(proposal_path(proposal))
      expect(proposal.reload.video_url).to eq "https://vimeo.com/7232823"
    end
  end

  # Phases for debates are no longer open to citizens: the form only opens for staff.
  describe "a debate" do
    let(:phase) { debate_phase }

    def submit
      post debates_path,
           params: { debate: texts.merge(projekt_phase_id: phase.id,
                                         image_attributes: { cached_attachment: "" }) }
    end

    def debate_of(user)
      Debate.create!(author: user, projekt_phase: running(ProjektPhase::DebatePhase.create!(
        projekt: create(:projekt), active: true
      )), resource_terms: "1", title: "Benches", description: "Where are they missing?")
    end

    it "refuses citizens, inside and outside the age group, and stores nothing" do
      phase.update!(age_restriction: adults_only)

      [adult, minor].each do |citizen|
        login_as(citizen)

        expect { submit }.not_to change(Debate, :count)
        expect_refusal(phase)
      end
    end

    it "refuses somebody from another area" do
      phase.update!(geozone_restricted: "only_geozones", geozone_restrictions: [create(:geozone)])
      adult.update_columns(plz: "12345", geozone_id: create(:geozone).id)
      login_as(adult)

      expect { submit }.not_to change(Debate, :count)
      expect_refusal(phase)
    end

    it "still takes the debate of staff, whatever the phase asks for" do
      phase.update!(age_restriction: adults_only)
      manager = create(:projekt_manager_assignment, :manage, projekt: phase.projekt).projekt_manager.user

      [create(:administrator).user, manager].each do |staff|
        login_as(staff)

        expect { submit }.to change(Debate, :count).by(1)
      end
    end

    it "moves no debate of a citizen into another phase" do
      debate = debate_of(minor)
      login_as(minor)

      expect { patch debate_path(debate), params: { debate: { projekt_phase_id: phase.id }} }
        .not_to change { debate.reload.projekt_phase_id }
      expect(response).to have_http_status(:redirect)
    end

    it "lets a manager move a debate only into a phase of their own project" do
      debate = debate_of(create(:projekt_manager).user)
      manager = debate.author
      create(:projekt_manager_assignment, :manage, projekt: debate.projekt,
                                                   projekt_manager: manager.projekt_manager)
      login_as(manager)

      patch debate_path(debate), params: { debate: { projekt_phase_id: phase.id }}

      expect_refusal(phase)
      expect(debate.reload.projekt_phase).not_to eq phase
    end
  end

  describe "a budget proposal" do
    let(:phase) { budget_phase }
    let(:model) { Budget::Investment }

    def submit(format: nil)
      post budget_investments_path(budget, format: format), params: { budget_investment: texts }
    end

    it_behaves_like "a contribution of the phase"

    it "sends the form that waits for an answer by script to the page of the project" do
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      expect { submit(format: :json) }.not_to change { Budget::Investment.unscoped.count }
      expect(response.parsed_body).to eq("status" => "failed", "redirect_url" => project_page(phase))
    end

    it "publishes no draft of somebody the phase excludes" do
      draft = create(:budget_investment, author: minor, heading: budget.heading,
                                         draft: true, published_at: nil)
      phase.update!(age_restriction: adults_only)
      login_as(minor)

      patch publish_draft_budget_investment_path(budget, draft), as: :json

      expect(response.parsed_body["redirect_url"]).to eq project_page(phase)
      expect(Budget::Investment.unscoped.find(draft.id)).to be_draft
    end

    it "publishes no draft where only staff may contribute" do
      draft = create(:budget_investment, author: adult, heading: budget.heading,
                                         draft: true, published_at: nil)
      phase.settings.find_by!(key: "feature.resource.users_can_create_investment_proposals")
           .update!(value: "")
      login_as(adult)

      patch publish_draft_budget_investment_path(budget, draft), as: :json

      expect(response).to have_http_status(:forbidden)
      expect(Budget::Investment.unscoped.find(draft.id)).to be_draft
    end
  end

  describe "the AI flow" do
    before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

    def generated
      { "title" => "A bench by the river", "description" => "<p>Nowhere to sit.</p>",
        "image_prompt" => "", "tag_list" => "" }
    end

    shared_examples "an AI flow of the phase" do
      it "does not open and writes no draft for somebody the phase excludes" do
        phase.update!(age_restriction: adults_only)
        login_as(minor)
        expect(ProposalAiDraft::GenerateDraftService).not_to receive(:call)

        get new_path
        expect(response).to redirect_to(project_page(phase))
        expect(flash[:alert]).to be_blank

        expect { post draft_path, params: { idea_text: "A bench" } }.not_to change { model.unscoped.count }
        expect_refusal(phase)
      end

      it "writes the draft of somebody the phase admits" do
        phase.update!(age_restriction: adults_only)
        login_as(adult)
        allow(ProposalAiDraft::GenerateDraftService).to receive(:call).and_return(generated)

        expect { post draft_path, params: { idea_text: "A bench" } }.to change { model.unscoped.count }.by(1)
      end

      it "hands in no draft of somebody the phase excludes, at none of its steps" do
        draft = draft_of(minor)
        phase.update!(age_restriction: adults_only)
        login_as(minor)

        patch update_path(draft), params: { model.model_name.param_key => texts }
        expect_refusal(phase)

        patch update_path(draft, format: :json), params: { model.model_name.param_key => texts }
        expect(response.parsed_body).to eq("status" => "failed", "redirect_url" => project_page(phase))

        patch publish_checked_path(draft)
        expect_refusal(phase)

        patch publish_path(draft)
        expect_refusal(phase)

        expect(model.unscoped.find(draft.id)).to be_draft
      end
    end

    describe "of a proposal" do
      let(:phase) { proposal_phase }
      let(:model) { Proposal }

      def new_path = generate_proposal_new_path(projekt_phase_id: phase.id)
      def draft_path = generate_proposal_draft_path(projekt_phase_id: phase.id)
      def update_path(...) = generate_proposal_update_draft_path(...)
      def publish_checked_path(...) = generate_proposal_publish_checked_path(...)
      def publish_path(...) = generate_proposal_publish_path(...)

      def draft_of(user)
        create(:proposal, author: user, projekt_phase: phase, draft: true, published_at: nil)
      end

      it_behaves_like "an AI flow of the phase"
    end

    describe "of a budget proposal" do
      let(:phase) { budget_phase }
      let(:model) { Budget::Investment }

      def new_path = generate_budget_investment_new_path(projekt_phase_id: phase.id)
      def draft_path = generate_budget_investment_draft_path(projekt_phase_id: phase.id)
      def update_path(...) = generate_budget_investment_update_draft_path(...)
      def publish_checked_path(...) = generate_budget_investment_publish_checked_path(...)
      def publish_path(...) = generate_budget_investment_publish_path(...)

      def draft_of(user)
        create(:budget_investment, author: user, heading: budget.heading, draft: true, published_at: nil)
      end

      it_behaves_like "an AI flow of the phase"

      it "does not open where only staff may contribute" do
        phase.settings.find_by!(key: "feature.resource.users_can_create_investment_proposals")
             .update!(value: "")
        login_as(adult)

        get new_path

        expect(response).to redirect_to(root_path)
      end
    end
  end
end
