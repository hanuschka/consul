require "rails_helper"

# "Was aus meinem Beitrag wurde" and the ways that lead there.
describe "What became of the own contributions", :evaluation_statements, type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let(:user) { create(:user, locale: "de") }
  let(:theme) do
    phase.evaluation_themes.create!(title: "Kühle Plätze", approved_at: 1.minute.from_now)
  end
  let!(:visibility) { phase.create_projekt_phase_evaluation_visibility!(show_themes: true) }
  let(:title) { "Was aus meinem Beitrag wurde" }
  let(:own_path) { projekt_phase_own_contributions_path(phase) }
  let(:html) { Capybara.string(response.body) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: false)
    Setting["ai.evaluation_statements"] = "active"
  end

  def own_proposal(*labels, **attributes)
    read_proposal(phase, *labels, author: user, **attributes)
  end

  def old_design
    allow(Setting).to receive(:new_design_enabled?).and_return(false)
  end

  describe "the page" do
    it "shows the steps of the own contributions, kept by no cache" do
      own_proposal("Bäume", theme: theme, title: "Bäume bitte", created_at: Time.zone.local(2026, 5, 3, 12))
      login_as(user)

      get own_path

      expect(response).to have_http_status(:ok)
      expect(response.headers["Cache-Control"]).to eq("no-store")
      expect(html).to have_css("h1", text: title)
      expect(html).to have_css("h2 a", text: "Bäume bitte")
      expect(html).to have_css("ol > li", text: "Eingegangen am 03.05.2026")
      expect(html).to have_css("ol > li", text: "Mit KI ausgewertet und von der Redaktion freigegeben am")
      expect(html).to have_css("ol > li", text: "Eingeflossen in 1 Thema")
      expect(html).to have_css("h3", text: "Kühle Plätze")
      expect(html).to have_css("mark", text: "Mehr Schatten am See")
      expect(html).to have_content("Die Antwort steht noch aus.")
    end

    it "shows nobody the contributions of somebody else, whatever the address says" do
      own_proposal("Bäume", theme: theme, title: "Bäume bitte")
      other = create(:user, locale: "de")
      read_proposal(phase, "Bänke", theme: theme, title: "Bänke bitte", author: other)
      login_as(other)

      [{}, { user_id: user.id }, { author_id: user.id }, { id: user.id }].each do |query|
        get projekt_phase_own_contributions_path(phase, query)

        expect(response.body).to include("Bänke bitte")
        expect(response.body).not_to include("Bäume bitte")
      end
    end

    it "contains nothing that is not public" do
      own_proposal("Bäume", theme: theme, title: "Erster")
      theme.update!(response: "Noch ein Entwurf der Antwort")
      own_proposal("Entwurf", theme: phase.evaluation_themes.create!(title: "Geheimes Thema"))
      late = phase.evaluation_themes.create!(title: "Spätes Thema", approved_at: 1.minute.from_now)
      own_proposal("Nachzügler", theme: late)
      statement("Nachzügler").update!(assigned_at: 1.hour.from_now)
      login_as(user)

      get own_path

      expect(html).to have_css("article", count: 3)
      expect(response.body).not_to include("Noch ein Entwurf")
      expect(response.body).not_to include("Geheimes Thema")
      expect(response.body).not_to include("Spätes Thema")
      expect(response.body.scan("steht aber noch in keinem veröffentlichten Thema").size).to eq(2)
    end

    it "shows a published answer as text" do
      own_proposal("Bäume", theme: theme)
      theme.update!(response: "Zwölf Bäume <script>alert(1)</script>")
      theme.publish_response!
      login_as(user)

      get own_path

      expect(html).to have_css("h4", text: "Was daraus folgt")
      expect(html).to have_content("Zwölf Bäume")
      expect(html).to have_no_content("Die Antwort steht noch aus")
      expect(response.body).not_to include("<script>alert(1)")
    end

    it "says so when no statement was found, and when there is no contribution" do
      read_proposal(phase, "Bäume", theme: theme)
      login_as(user)
      get own_path
      expect(response.body).to include("Sie haben hier keinen Beitrag eingereicht")

      own_proposal
      get own_path
      expect(response.body).to include("In diesem Beitrag wurde keine einzelne Aussage erkannt. " \
                                       "Er liegt der Redaktion vollständig vor.")
    end

    it "asks to sign in and leads back" do
      own_proposal("Bäume", theme: theme)

      get own_path
      expect(response).to redirect_to(new_user_session_path)

      post user_session_path, params: { user: { login: user.email, password: user.password }}
      expect(response).to redirect_to(own_path)
    end

    it "does not exist while visitors cannot see the themes" do
      own_proposal("Bäume", theme: theme)
      login_as(user)

      visibility.update!(show_themes: false)
      expect { get own_path }.to raise_error(ActiveRecord::RecordNotFound)

      visibility.update!(show_themes: true)
      phase.update!(frontend_visibility: false)
      expect { get own_path }.to raise_error(ActiveRecord::RecordNotFound)

      phase.update!(frontend_visibility: true)
      theme.withdraw_approval!
      expect { get own_path }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "does not exist in a projekt the person cannot see" do
      own_proposal("Bäume", theme: theme)
      login_as(user)
      allow_any_instance_of(Projekt).to receive(:visible_for?).and_return(false)

      expect { get own_path }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "works in the old design" do
      old_design
      own_proposal("Bäume", theme: theme)
      login_as(user)

      get own_path

      expect(html).to have_css("h3", text: "Kühle Plätze")
    end
  end

  describe "the way from the public evaluation" do
    def evaluation_as(viewer)
      logout
      login_as(viewer) if viewer
      get projekt_phase_footer_tab_page_path(projekt.page, phase, format: :js, locale: :de,
                                                                  section: "ai_evaluation"), xhr: true
      response.body
    end

    it "tells only the contributor how many contributions are theirs" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      allow_any_instance_of(ActionController::Base).to receive(:perform_caching).and_return(true)
      2.times { own_proposal("Bäume #{it}", theme: theme) }

      expect(evaluation_as(user)).to include("2 Beiträge sind von Ihnen", own_path)

      [nil, create(:user, locale: "de")].each do |viewer|
        expect(evaluation_as(viewer)).to include("Kühle Plätze")
        expect(response.body).not_to include("sind von Ihnen")
        expect(response.body).not_to include("own_contributions")
      end
    end

    it "is not there while only the editors see the themes" do
      admin = create(:administrator, user: create(:user, locale: "de")).user
      read_proposal(phase, "Bäume", theme: theme, author: admin)
      visibility.update!(show_themes: false)

      expect(evaluation_as(admin)).to include("Kühle Plätze")
      expect(response.body).not_to include("own_contributions")
    end
  end

  describe "the way from a contribution" do
    def link_for(viewer, path)
      logout
      login_as(viewer) if viewer
      get path
      expect(response).to have_http_status(:ok)
      Capybara.string(response.body).has_css?("a[href='#{own_path}']", text: viewer && title)
    end

    [true, false].each do |new_design|
      it "is there for the author of a proposal only, #{new_design ? "new" : "old"} design" do
        old_design unless new_design
        proposal = own_proposal("Bäume", theme: theme)

        expect(link_for(user, proposal_path(proposal))).to be(true)
        expect(link_for(create(:user, locale: "de"), proposal_path(proposal))).to be(false)
        expect(link_for(nil, proposal_path(proposal))).to be(false)

        visibility.update!(show_themes: false)
        expect(link_for(user, proposal_path(proposal))).to be(false)
      end

      it "is there for the author of a budget proposal only, #{new_design ? "new" : "old"} design" do
        old_design unless new_design
        investment = own_investment

        path = budget_investment_path(investment.budget, investment)
        expect(link_for(user, path)).to be(true)
        expect(link_for(create(:user, locale: "de"), path)).to be(false)
      end
    end

    it "is not there for who entered it for somebody else" do
      own_proposal("Bäume", theme: theme)
      entered = own_proposal("Bänke", theme: theme, on_behalf_of: "Maria Muster")

      expect(link_for(user, proposal_path(entered))).to be(false)
    end

    # A budget phase takes the place of the proposal phase, themes included.
    def own_investment
      budget_phase = create(:budget_phase, projekt: projekt, active: true)
      budget_phase.create_projekt_phase_evaluation_visibility!(show_themes: true)
      heading = create(:budget_heading, group: create(:budget_group, budget: budget_phase.reload.budget))
      investment = create(:budget_investment, heading: heading, author: user)
      text = EvaluationStatements::ContributionText.new(investment)
      source = budget_phase.evaluation_sources.create!(source: investment, status: :done,
                                                       text_digest: text.digest)
      budget_theme = budget_phase.evaluation_themes.create!(title: "Sitzen", approved_at: 1.minute.from_now)
      source.evaluation_statements.create!(start_pos: 0, end_pos: 5, kind: :problem, label: "Bänke",
                                           evaluation_theme: budget_theme, assigned_at: Time.current)
      allow(self).to receive(:own_path).and_return(projekt_phase_own_contributions_path(budget_phase))
      investment
    end
  end

  describe "the way from a comment" do
    let(:phase) { create(:comment_phase, projekt: projekt, active: true) }
    let(:comment) do
      create(:comment, commentable: phase, user: user, body: "Mehr Bänke bitte",
                       created_at: Time.zone.local(2026, 5, 3, 12))
    end

    before do
      text = EvaluationStatements::ContributionText.new(comment)
      source = phase.evaluation_sources.create!(source: comment, status: :done, text_digest: text.digest)
      source.evaluation_statements.create!(start_pos: 0, end_pos: 10, kind: :problem, label: "Bänke",
                                           evaluation_theme: theme, assigned_at: Time.current)
    end

    it "is there for who wrote it, and the page names the comment by its date" do
      login_as(user)
      get own_path
      expect(html).to have_link("Kommentar vom 03.05.2026", href: comment_path(comment))

      [[user, true], [create(:user, locale: "de"), false]].each do |viewer, shown|
        logout
        login_as(viewer)
        get projekt_phase_footer_tab_page_path(projekt.page, phase, format: :js, locale: :de), xhr: true
        expect(response.body.include?("own_contributions")).to be(shown)
      end
    end
  end

  describe "the way from the account" do
    [true, false].each do |new_design|
      it "lists the projekt with the number of own contributions, #{new_design ? "new" : "old"} design" do
        old_design unless new_design
        own_proposal("Bäume", theme: theme)
        login_as(user)

        get account_path

        expect(html).to have_css("h2", text: "Ergebnisse zu meinen Beiträgen")
        expect(html).to have_link(projekt.title, href: own_path)
        expect(html).to have_content("1 Beitrag von Ihnen")
      end
    end

    it "says nothing without results" do
      login_as(user)
      get account_path

      expect(response.body).not_to include("Ergebnisse zu meinen Beiträgen")
    end
  end
end
