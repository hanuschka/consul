require "rails_helper"

describe "Public pages", type: :request do
  static_slugs = %w[accessibility conditions contact_us faq impressum netiquette
                    open_source privacy census_terms]

  include_context "with every process switched on"
  include_context "with a projekt of every phase type"

  let(:slug) { projekt.page.slug }

  it "has the static pages from the seeds" do
    expect(SiteCustomization::Page.pluck(:slug)).to include(*static_slugs)
  end

  shared_examples "public pages without a server error" do
    before { login_as(user) if user }

    it "renders the home page and the overviews" do
      [root_path, projekts_path, projekt_events_path, deficiency_reports_path, municipal_plans_path,
       archive_municipal_plans_path, offers_path, ideas_path].each do |path|
        get path

        expect(response.status).to be < 500, "#{path} answered #{response.status}"
      end
    end

    it "renders the projekt page" do
      get page_path(slug)

      expect(response).to have_http_status(:ok)
    end

    (SmokePages::PHASE_TYPES - ["DebatePhase"]).each do |type|
      it "renders the projekt page and the footer tab of the #{type}" do
        phase = phases[type]

        get page_path(slug, projekt_phase_id: phase.id)

        expect(response).to have_http_status(:ok)

        get projekt_phase_footer_tab_page_path(slug, phase.id, format: :js), xhr: true

        expect(response).to have_http_status(:ok)
      end
    end

    it "renders the projekt page but no footer tab for the DebatePhase, which citizens never see" do
      phase = phases["DebatePhase"]

      get page_path(slug, projekt_phase_id: phase.id)

      expect(response).to have_http_status(:ok)

      get projekt_phase_footer_tab_page_path(slug, phase.id, format: :js), xhr: true

      expect(response).to have_http_status(:not_found)
    end

    it "renders a proposal" do
      proposal = create(:proposal, projekt_phase: phases["ProposalPhase"])

      get proposal_path(proposal)

      expect(response.status).to be < 500
    end

    it "renders a debate" do
      debate = Debate.create!(title: "A new town square",
                              description: "How should the new town square be used in summer?",
                              author: create(:user), projekt_phase: phases["DebatePhase"],
                              resource_terms: "1")

      get debate_path(debate)

      expect(response.status).to be < 500
    end

    it "renders a deficiency report" do
      get deficiency_report_path(create(:deficiency_report))

      expect(response.status).to be < 500
    end

    it "renders a published municipal plan" do
      get municipal_plan_path(create(:municipal_plan, :published))

      expect(response.status).to be < 500
    end

    it "renders the account, sign-in and registration pages" do
      [account_path, new_user_session_path, new_user_registration_path].each do |path|
        get path

        expect(response.status).to be < 500, "#{path} answered #{response.status}"
      end
    end

    static_slugs.each do |static_slug|
      it "renders the static page #{static_slug}" do
        get page_path(static_slug)

        expect(response.status).to be < 500
      end
    end
  end

  context "as a guest" do
    let(:user) { nil }

    include_examples "public pages without a server error"
  end

  context "as a verified citizen" do
    let(:user) { create(:user, :verified) }

    include_examples "public pages without a server error"
  end
end
