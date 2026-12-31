require "rails_helper"

describe "Statements of a phase", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:phase) { create(:proposal_phase, active: true) }
  let(:path) { adm_projekts_phase_evaluation_statements_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Ai::Settings).to receive_messages(feature_enabled?: true, ai_available?: true)
    Setting["ai.evaluation_statements"] = "active"
    login_as(admin)
  end

  def proposal(description, **attributes)
    create(:proposal, projekt_phase: phase, admin_accepted: true, description: description, **attributes)
  end

  def read!(contribution, *statements, status: :done)
    source = contribution.evaluation_sources.create!(
      projekt_phase: phase, status: status,
      text_digest: EvaluationStatements::ContributionText.new(contribution).digest
    )
    statements.each do |statement|
      source.evaluation_statements.create!(kind: :problem, label: "Kurz", assigned_at: Time.current, **statement)
    end
  end

  def page
    get path
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  it "marks the statements in the contribution and lists them below" do
    phase.update!(evaluation_statements_status: :completed)
    contribution = proposal(
"<p>Mehr Schatten.</p><p>Die Bänke sind kaputt, und nachts ist es zu dunkel.</p>", title: "Spielplatz")
    text = EvaluationStatements::ContributionText.new(contribution).text
    second = text.index("Die")
    read!(contribution,
          { start_pos: 0, end_pos: 14, label: "Schatten fehlt", kind: :solution },
          { start_pos: second, end_pos: text.length, label: "Bänke kaputt" },
          { start_pos: second, end_pos: text.length, label: "Beleuchtung fehlt" })

    html = page

    expect(html.all("mark sup").map(&:text)).to eq(["1", "2, 3"])
    expect(html.all(".adm-statement-list li").map { it.text.squish })
      .to eq(["Lösung Schatten fehlt", "Problem Bänke kaputt", "Problem Beleuchtung fehlt"])
    expect(html).to have_link("Spielplatz", href: adm_projekts_phase_proposal_path(phase, contribution))
    expect(html).to have_text("1 Beitrag · 3 Aussagen · 0 Themen · 3 nicht zugeordnet", normalize_ws: true)
    expect(html).not_to have_css(".kern-alert")
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "says what could not be read, is outdated or holds no statement" do
    phase.update!(evaluation_statements_status: :completed)
    read!(proposal("Hallo zusammen"))
    phase.evaluation_sources.create!(source: proposal("Kaputt"), status: :failed)
    edited = proposal("Die Bank ist alt")
    read!(edited, { start_pos: 0, end_pos: 16 })
    edited.update!(description: "Die Bank ist neu")

    html = page

    expect(html).to have_css(".kern-alert--warning",
text: "1 von 3 Beiträgen konnte nicht ausgewertet werden")
    expect(html).to have_css(".kern-alert--info", text: "1 Beitrag ist neu oder wurde geändert")
    expect(html).to have_text("In diesem Beitrag wurde keine einzelne Aussage erkannt.")
    expect(html).to have_text("Der Beitrag wurde seit der Auswertung geändert.")
    expect(html).not_to have_css("mark")
  end

  it "leaves out a hidden contribution" do
    contribution = proposal("Verborgen", title: "Nicht zu sehen")
    read!(contribution, { start_pos: 0, end_pos: 9 })
    contribution.hide

    expect(page).not_to have_text("Nicht zu sehen")
  end

  it "shows comments and escapes what they contain" do
    comment_phase = create(:comment_phase, active: true)
    comment = create(:comment, commentable: comment_phase, body: "Gut <script>alert(1)</script> so")

    get adm_projekts_phase_evaluation_statements_path(comment_phase)

    expect(response.body).not_to include("<script>alert(1)")
    expect(Capybara.string(response.body)).to have_link("Kommentar", href: comment_path(comment))
  end

  it "lists budget investments" do
    budget_phase = create(:budget_phase, active: true)
    heading = create(:budget_heading, group: create(:budget_group, budget: budget_phase.reload.budget))
    investment = create(:budget_investment, heading: heading, title: "Brunnen")

    get adm_projekts_phase_evaluation_statements_path(budget_phase)

    expect(Capybara.string(response.body))
      .to have_link("Brunnen", href: adm_projekts_phase_budget_investment_path(budget_phase, investment))
  end

  it "asks before everything is read again, and offers it only after a first run" do
    2.times { proposal("Text #{it}") }

    labels = page.all("button[data-url] .kern-label:last-child").map(&:text)
    expect(labels).to eq(["Aussagen finden"])

    phase.update!(evaluation_statements_status: :completed)
    button = page.find("button", text: "Alles neu auswerten")

    expect(button["data-adm--phase-regenerate-confirm-param"]).to start_with("Alle 2 Beiträge neu auswerten?")
    expect(button["data-url"]).to eq("#{path}?restart=true")
  end

  it "keeps the statements but offers no run while the AI is not available" do
    allow(Ai::Settings).to receive(:ai_available?).and_return(false)
    proposal("Text")

    html = page

    expect(html).to have_css("button[disabled]", text: "Aussagen finden")
    expect(html).to have_css(".kern-alert--warning", text: "Die KI ist gerade nicht verfügbar")
  end

  it "starts one run and reports it" do
    proposal("Text")

    expect { 2.times { post path } }.to have_enqueued_job(EvaluationStatements::ExtractJob).once
    expect(response.parsed_body).to eq("status" => "processing")
    get status_adm_projekts_phase_evaluation_statements_path(phase)
    expect(response.parsed_body).to eq("status" => "processing")
  end

  it "shows only the progress while a run is going on" do
    phase.update!(evaluation_statements_status: :processing, evaluation_statements_active_at: Time.current)
    proposal("Text", title: "Spielplatz")
    expect(EvaluationStatements::Overview).not_to receive(:new)

    html = page

    expect(html).to have_css("[data-adm--phase-regenerate-target='loading']:not([hidden])")
    expect(html).not_to have_text("Spielplatz")
  end

  it "reports a run that died as failed" do
    phase.update!(evaluation_statements_status: :processing, evaluation_statements_active_at: 1.hour.ago)
    proposal("Text")

    get status_adm_projekts_phase_evaluation_statements_path(phase)

    expect(response.parsed_body).to eq("status" => "failed")
    expect(page).to have_css(".kern-alert--warning", text: "Die letzte Auswertung wurde nicht fertig")
  end

  it "says what to do when a restart has read everything but built no themes" do
    phase.update!(evaluation_statements_status: :failed, evaluation_statements_restart: true)
    read!(proposal("Mehr Schatten."), { start_pos: 0, end_pos: 14, assigned_at: nil })

    html = page

    expect(html).to have_css(".kern-alert--warning", text: "Die Themen wurden nicht neu gebildet")
    expect(html).not_to have_text("Was schon ausgewertet ist, bleibt erhalten")
  end

  it "does not exist for other phases" do
    other = create(:voting_phase, active: true)

    expect { get adm_projekts_phase_evaluation_statements_path(other) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "does not exist while the setting is off" do
    Setting["ai.evaluation_statements"] = ""

    expect { get path }.to raise_error(ActiveRecord::RecordNotFound)
    login_as(admin)
    expect { post path }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "is closed to a projekt manager of another projekt" do
    login_as(create(:projekt_manager).user)

    get path
    expect(response).to redirect_to(root_path)
    expect { post path }.not_to have_enqueued_job
  end

  describe "the way in from the evaluation" do
    before do
      evaluation = phase.projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
      evaluation.projekt_phase_evaluations.create!(
        projekt_phase: phase, status: :completed, generated_at: Time.current,
        data: { "phase_id" => phase.id, "phase_type" => phase.type, "stats" => {},
                "ai_stats" => { "summary" => "Kurz." }}
      )
    end

    it "is there only while the setting is on" do
      get evaluation_adm_projekts_phase_path(phase)
      expect(Capybara.string(response.body))
        .to have_css("custom-tab-panel[for='ai'] a[href='#{path}']", text: "Themen prüfen und freigeben")

      Setting["ai.evaluation_statements"] = ""
      get evaluation_adm_projekts_phase_path(phase)
      expect(Capybara.string(response.body)).to have_no_link(href: path)
    end
  end
end
